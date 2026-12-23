###############################################################################
# mm3 - triple matrix multiply chained: E = A*B, F = C*D, G = E*F
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX1 only (no AVX-512). All loops are generic over runtime sizes.
###############################################################################
    .text
    .globl mm3
    .type  mm3, @function

###############################################################################
# Macro implementing one "row accumulation" (i-k-j) matrix product:
#
#   for i in 0..mx-1:
#       zero Out row i (vector chunks + scalar tail)
#       for k in 0..ik-1:
#           broadcast scalar X[i][k]
#           Out row [0..my-1] += broadcast * Y row k (vector chunks + tail)
#
# Register roles inside the macro (all volatile, no calls occur):
#   r11 = outer row counter (counts down)
#   rcx = k counter (counts up)
#   rdx = byte column offset j
#   r9  = current X row pointer (advanced by ik*8 per outer iteration)
#   r10 = current output row pointer (advanced by my*8 per outer iteration)
#   r8  = current Y row pointer (reset to Y base per outer iteration,
#                                 advanced by my*8 per k iteration)
#   rdi = ik (inner-dimension count) for the X row advance
#   rsi = my*8 (row stride in bytes of Y and Out)
#   rax = scratch for bound computation
#   ymm0 = broadcast scalar, ymm1 = zero vector, ymm2/ymm3 = scratch
#
# Parameters:
#   XSRC, YSRC, OSRC : load-source operands for X, Y, Out base pointers
#   MX, IK, MY       : registers holding the mx / ik / my counts
###############################################################################
.macro MM XSRC, YSRC, OSRC, MX, IK, MY
    mov    \MX, %r11                # i = mx (counts down)
    mov    \IK, %rdi                # ik
    lea    (,\MY,8), %rsi           # rsi = my*8 (row stride in bytes)
    mov    \XSRC, %r9               # Xrow = X
    mov    \OSRC, %r10              # Rrow = Out
.Louter\@:
    mov    \YSRC, %r8               # Yrow = Y

    # ---- zero the output row: 32-byte chunks ----
    xor    %edx, %edx               # j = 0
.Lzv\@:
    lea    32(%rdx), %rax
    cmp    %rsi, %rax
    ja     .Lzt\@                   # full chunk does not fit -> tail
    vmovupd %ymm1, (%r10,%rdx)
    add    $32, %rdx
    jmp    .Lzv\@
.Lzt\@:                              # ---- zero tail: 1..3 doubles ----
    cmp    %rsi, %rdx
    jae    .Lzdone\@
    vmovsd %xmm1, (%r10,%rdx)        # low 64 bits of ymm1 are zero
    add    $8, %rdx
    jmp    .Lzt\@
.Lzdone\@:

    # ---- k loop ----
    xor    %ecx, %ecx
.Lk\@:
    cmp    %rdi, %rcx
    jae    .Lkdone\@                # k == ik
    vmovddup (%r9,%rcx,8), %ymm0     # b = X[i][k] in all 4 lanes
    xor    %edx, %edx               # j = 0

.Lv\@:                               # ---- vector loop: 4 doubles/chunk ----
    lea    32(%rdx), %rax
    cmp    %rsi, %rax
    ja     .Ltail\@                 # full chunk does not fit -> tail
    vmovupd (%r10,%rdx), %ymm2       # t = R[j..j+3]
    vmulpd (%r8,%rdx), %ymm0, %ymm3  # b * Yrow[j..j+3]
    vaddpd %ymm3, %ymm2, %ymm2       # t += product
    vmovupd %ymm2, (%r10,%rdx)
    add    $32, %rdx
    jmp    .Lv\@

.Ltail\@:                            # ---- scalar tail: 1..3 doubles ----
    cmp    %rsi, %rdx
    jae    .Ljdone\@
    vmovsd (%r8,%rdx), %xmm2         # Yrow[j]
    vmulsd %xmm0, %xmm2, %xmm2       # * b
    vaddsd (%r10,%rdx), %xmm2, %xmm2 # + R[j]
    vmovsd %xmm2, (%r10,%rdx)
    add    $8, %rdx
    jmp    .Ltail\@
.Ljdone\@:
    add    %rsi, %r8                # Yrow += my*8
    inc    %rcx
    jmp    .Lk\@
.Lkdone\@:
    lea    (%r9,%rdi,8), %r9        # Xrow += ik*8
    add    %rsi, %r10               # Rrow += my*8
    dec    %r11
    jnz    .Louter\@
.endm

###############################################################################
# mm3
###############################################################################
mm3:
    push   %rbp                     # 6 pushes = 48 bytes; return addr at 48(%rsp)
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Callee-saved live values across all three products
    mov    %rdi, %rbx               # ni
    mov    %rsi, %r12               # nj
    mov    %rdx, %rbp               # nk (saved; needed as product-1 ik)
    mov    %rcx, %r15               # nl
    mov    %r8,  %rbp               # nm  (5th arg lives in r8!)
    mov    %r9,  %r13               # E

    # Stack arguments (6 pushes + return address = 56-byte offset base):
    #   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
    #   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)
    mov    72(%rsp), %r14           # F (written by product 2, read by product 3)

    # Zero vector, stays zero for the whole body (nothing writes ymm1)
    vxorpd %ymm1, %ymm1, %ymm1

    # Product 1: E = A*B   (mx=ni, ik=nk, my=nj)
    # A row stride nk*8, B/E row stride nj*8
    MM     56(%rsp), 64(%rsp), %r13, %rbx, %rdx, %r12

    # Product 2: F = C*D   (mx=nj, ik=nm, my=nl)
    # C row stride nm*8, D/F row stride nl*8
    MM     80(%rsp), 88(%rsp), %r14, %r12, %rbp, %r15

    # Product 3: G = E*F   (mx=ni, ik=nj, my=nl)
    # E row stride nj*8, F/G row stride nl*8
    MM     %r13, %r14, 96(%rsp), %rbx, %r12, %r15

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm3, .-mm3
