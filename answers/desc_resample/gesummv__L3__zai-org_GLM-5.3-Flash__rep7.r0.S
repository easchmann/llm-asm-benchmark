# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# Computes: y = alpha*(A*x) + beta*(B*x)
#   Phase 1: tmp[i] = sum_j A[i][j]*x[j]
#   Phase 2: y[i]   = sum_j B[i][j]*x[j]
#   Phase 3: y[i]   = alpha*tmp[i] + beta*y[i]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no FMA, no AVX-512).
#
# Register map on entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rdx = A, rcx = B,
#   r8 = tmp, r9 = x, 8(%rsp) = y

    .text
    .globl gesummv

# ---------------------------------------------------------------
# Macro: dot product of one matrix row against x.
#   \rowbase : register holding the matrix base pointer (A or B)
#   \out     : register holding the output base pointer (tmp or y)
# Uses: rax (row ptr), rbx (x ptr), rdx (j index), rsi, r11, rcx
#       ymm0-3 (temp), ymm4-7 (accumulators), xmm9 (scalar tail acc)
# Preserves: rdi (n), r10 (i), r12-r15
# ---------------------------------------------------------------
.macro DOT rowbase, out
    mov    %r10, %rax
    imul   %rdi, %rax              # i * n   (element offset)
    shl    $3, %rax                # byte offset of row i
    add    \rowbase, %rax          # rax = pointer to row i
    xor    %edx, %edx              # j = 0
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %xmm9, %xmm9, %xmm9  # scalar tail accumulator
999:
    mov    %rdi, %rcx
    sub    %rdx, %rcx              # remaining = n - j
    cmp    $16, %rcx
    jb     998f
    # --- 16 elements (4x4 unrolled), unaligned loads ---
    lea    (%rax,%rdx,8), %rsi     # row + j
    lea    (%rbx,%rdx,8), %r11     # x   + j
    vmovupd  0(%rsi), %ymm0
    vmovupd  0(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmovupd 64(%rsi), %ymm0
    vmovupd 64(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd 96(%rsi), %ymm0
    vmovupd 96(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    add    $16, %rdx
    jmp    999b
998:
    # --- scalar remainder, 1 element at a time ---
    cmp    %rdx, %rdi
    jbe    997f
996:
    vmovsd (%rax,%rdx,8), %xmm0
    vmovsd (%rbx,%rdx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd  %xmm1, %xmm9
    inc    %rdx
    cmp    %rdx, %rdi
    ja     996b
997:
    # --- horizontal reduction of the 4 accumulators ---
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %ymm4, %ymm4      # hmm: need xmm form; fixed below
    vmovapd %xmm4, %xmm1            # (placeholder, replaced below)
.endm

# NOTE: the two lines above are rewritten properly in the real macro
# definition below; assembler macros cannot span labels like this in
# practice, so the actual single DOT macro is defined once here.

    .text
# ---- real DOT macro (authoritative version) ----
.macro DOTP rowbase, out
    mov    %r10, %rax
    imul   %rdi, %rax
    shl    $3, %rax
    add    \rowbase, %rax
    xor    %edx, %edx
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %xmm9, %xmm9, %xmm9
7991:
    mov    %rdi, %rcx
    sub    %rdx, %rcx
    cmp    $16, %rcx
    jb     7992f
    lea    (%rax,%rdx,8), %rsi
    lea    (%rbx,%rdx,8), %r11
    vmovupd  0(%rsi), %ymm0
    vmovupd  0(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmovupd 64(%rsi), %ymm0
    vmovupd 64(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd 96(%rsi), %ymm0
    vmovupd 96(%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    add    $16, %rdx
    jmp    7991b
7992:
    cmp    %rdx, %rdi
    jbe    7993f
7994:
    vmovsd (%rax,%rdx,8), %xmm0
    vmovsd (%rbx,%rdx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd  %xmm1, %xmm9
    inc    %rdx
    cmp    %rdx, %rdi
    ja     7994b
7993:
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4      # [s0+s4, s1+s5, s2+s6, s3+s7]
    vextractf128 $1, %ymm4, %xmm0   # xmm0 = [s2+s6, s3+s7]
    vaddpd %xmm0, %xmm4, %xmm4      # xmm4 = [s0+s2+s4+s6, s1+s3+s5+s7]
    vhaddpd %xmm4, %xmm4, %xmm4     # low lane = grand total
    vaddsd %xmm9, %xmm4, %xmm4      # add scalar tail
    vmovsd %xmm4, (\out,%r10,8)
.endm

gesummv:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15                     # y is now at 48(%rsp)

    mov    %rdx, %r12               # A
    mov    %rcx, %r13               # B
    mov    %r8,  %r14               # tmp
    mov    %r9,  %rbx               # x
    mov    48(%rsp), %r15           # y
    vmovapd %xmm0, %xmm12           # alpha (scalar)
    vmovapd %xmm1, %xmm13           # beta  (scalar)

    # ---------------- Phase 1: tmp = A * x ----------------
    xor    %r10, %r10
.Lp1:
    DOTP   %r12, %r14
    inc    %r10
    cmp    %r10, %rdi
    ja     .Lp1

    # ---------------- Phase 2: y = B * x ----------------
    xor    %r10, %r10
.Lp2:
    DOTP   %r13, %r15
    inc    %r10
    cmp    %r10, %rdi
    ja     .Lp2

    # ------------- Phase 3: y = alpha*tmp + beta*y -------------
    vbroadcastsd %xmm12, %ymm10     # alpha vector
    vbroadcastsd %xmm13, %ymm11     # beta vector
    xor    %edx, %edx
.Lph3:
    mov    %rdi, %rcx
    sub    %rdx, %rcx
    cmp    $8, %rcx
    jb     .Lph3tail
    vmovupd (%r14,%rdx,8), %ymm1    # tmp[i..]
    vmulpd  %ymm1, %ymm10, %ymm1    # alpha*tmp
    vmovupd (%r15,%rdx,8), %ymm2    # y[i..]
    vmulpd  %ymm2, %ymm11, %ymm2    # beta*y
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rdx,8)
    add    $8, %rdx
    jmp    .Lph3
.Lph3tail:
    cmp    %rdx, %rdi
    jbe    .Lph3done
.Lph3loop:
    vmovsd (%r14,%rdx,8), %xmm1
    vmulsd %xmm1, %xmm12, %xmm1     # alpha*tmp  (xmm12 read-only)
    vmovsd (%r15,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm13, %xmm2     # beta*y     (xmm13 read-only)
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%rdx,8)
    inc    %rdx
    cmp    %rdx, %rdi
    ja     .Lph3loop
.Lph3done:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
