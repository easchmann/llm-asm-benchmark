# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# E = A*B, F = C*D, G = E*F
# GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 only (no AVX-512).
# Leaf function: no calls, no vzeroupper-before-call issues.

    .text
    .p2align 4
    .globl mm3
    .type  mm3, @function
mm3:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $40, %rsp              # rsp now 16-byte aligned

    # spill sizes (they are needed across all three phases)
    mov    %rdi, 0(%rsp)          # ni
    mov    %rsi, 8(%rsp)          # nj
    mov    %rdx, 16(%rsp)         # nk
    mov    %rcx, 24(%rsp)         # nl
    mov    %r8,  32(%rsp)         # nm

    # load stack-passed pointers (stack args begin at entry_rsp+8;
    # entry_rsp = current rsp + 40 + 48, so first stack arg is at rsp+96)
    mov    96(%rsp),  %rbx        # A
    mov    104(%rsp), %rbp        # B
    mov    112(%rsp), %r12        # F
    mov    120(%rsp), %r13        # C
    mov    128(%rsp), %r14        # D
    mov    136(%rsp), %r15        # G
                                  # r9 = E (already in r9, never clobbered)

# PHASE outreg, rightreg, leftreg, wslot, nislot, kslot
#
# One matrix multiply, inner dim k, row width w:
#   out is (ni x w), right is (k x w), left is (ni x k).
# The right-matrix row stride equals the output row stride (both w*8 bytes).
# The left matrix is walked linearly (8 bytes per k), consuming exactly one
# full row (k elements) per outer iteration, so over the whole i loop it
# consumes the entire left matrix with no index arithmetic.
#
# Register roles:
#   r10 = current output row base (advanced by rowbytes per i)
#   r8  = current right-matrix row base (RESET to rightreg at each i,
#         advanced by rowbytes per k)
#   r11 = linear walk pointer through the left matrix
#   rax = byte column offset, rsi = vector loop byte limit (nvbytes)
#   rdx = rowbytes (also scalar-tail byte limit)
#   rcx = k-loop counter, rdi = i-loop counter
#   ymm0 = zero, ymm1 = broadcast scalar, ymm2/ymm3 = data
.macro PHASE outreg, rightreg, leftreg, wslot, nislot, kslot
    mov    \wslot, %rsi           # w = row width in elements
    mov    %rsi, %rdx
    shl    $3, %rdx               # rdx = rowbytes (out row & right row stride)
    mov    %rsi, %rax
    and    $-4, %rax              # nv = w & ~3 (elements done by vector loop)
    shl    $3, %rax
    mov    %rax, %rsi             # rsi = nvbytes (vector byte limit)

    mov    \outreg, %r10          # r10 = current output row base
    mov    \leftreg, %r11         # r11 = walks the left matrix linearly
    vpxor  %ymm0, %ymm0, %ymm0    # ymm0 = zero (low lane used too)
    mov    \nislot, %rdi          # rdi = outer loop counter
.Li\@:
    mov    \rightreg, %r8         # r8 = right-matrix base, reset per output row
    # ---- zero-init the output row (w elements at [r10]) ----
    xor    %eax, %eax
.Lzv\@:
    cmp    %rsi, %rax
    jae    .Lzt\@
    vmovupd %ymm0, (%r10,%rax)
    add    $32, %rax
    jmp    .Lzv\@
.Lzt\@:                            # scalar zero tail (w & 3 elements)
    cmp    %rdx, %rax
    jae    .Lzd\@
    vmovsd %xmm0, (%r10,%rax)
    add    $8, %rax
    jmp    .Lzt\@
.Lzd\@:
    # ---- k accumulation loop ----
    mov    \kslot, %rcx
.Lk\@:
    vbroadcastsd (%r11), %ymm1     # ymm1 = left[i,k] (8-byte read, no over-read)
    xor    %eax, %eax
.Lvv\@:
    cmp    %rsi, %rax
    jae    .Lvt\@
    vmovupd (%r8,%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3    # ymm3 = left[i,k] * right-row-slice
    vmovupd (%r10,%rax), %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3    # ymm3 += out-row-slice
    vmovupd %ymm3, (%r10,%rax)
    add    $32, %rax
    jmp    .Lvv\@
.Lvt\@:                            # scalar tail (1..3 doubles)
    cmp    %rdx, %rax
    jae    .Lvd\@
    vmovsd  (%r8,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vmovsd  (%r10,%rax), %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rax)
    add    $8, %rax
    jmp    .Lvt\@
.Lvd\@:
    add    %rdx, %r8              # next row of the right matrix
    add    $8, %r11               # next element of the left matrix
    dec    %rcx
    jnz    .Lk\@
    add    %rdx, %r10             # next output row
    dec    %rdi
    jnz    .Li\@
.endm

    # Phase 1: E = A * B   (row width nj, rows ni, k-dim nk)
    PHASE  %r9,  %rbp, %rbx, 8(%rsp),  0(%rsp), 16(%rsp)

    # Phase 2: F = C * D   (row width nl, rows nj, k-dim nm)
    PHASE  %r12, %r14, %r13, 24(%rsp), 8(%rsp), 32(%rsp)

    # Phase 3: G = E * F   (row width nl, rows ni, k-dim nj)
    PHASE  %r15, %r12, %r9,  24(%rsp), 0(%rsp), 8(%rsp)

    vzeroupper
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size mm3, .-mm3
