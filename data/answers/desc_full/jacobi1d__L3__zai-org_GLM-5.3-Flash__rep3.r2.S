# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep:
#   pass1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   pass2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
# (pass2 uses the B values just written; boundary elements are never written)
#
# Each pass computes the interior with a scalar prologue for indices
# 1..(m & 3), then a 4-wide AVX vector loop for the rest, where m = n-2.
# The vector loop's read window never goes past element n-1 and its
# stores never go past element n-2.

    .text
    .globl  jacobi1d
    .p2align 4

    .section .rodata
    .p2align 3
.LC0:
    .double 3.0

    .text
jacobi1d:
    vmovsd      .LC0(%rip), %xmm1        # xmm1 = 3.0 (scalar divide)
    vbroadcastsd .LC0(%rip), %ymm3        # ymm3 = 3.0 broadcast (vector divide)
    mov         %rdi, %r8                 # r8 = timestep counter

.Ltstep:
    # ================= pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ===============
    # src = A (%rdx), dst = B (%rcx)
    mov         %rsi, %rax
    sub         $2,  %rax                 # rax = m = n - 2
    mov         %rax, %r9
    shl         $3,  %r9                  # r9 = 8*m (end byte offset)
    mov         %rax, %r10
    and         $3,  %r10                 # r10 = rem = m & 3
    mov         %r10, %r11
    shl         $3,  %r11                 # r11 = 8*rem (vector start offset)
    mov         $1,  %rdi                 # first scalar index = 1
    test        %r10, %r10
    je          .Lp1ve
.Lp1s:
    vmovsd      (%rdx,%rdi,8),   %xmm0    # src[i]
    vaddsd      -8(%rdx,%rdi,8), %xmm0, %xmm0   # += src[i-1]
    vaddsd      8(%rdx,%rdi,8),  %xmm0, %xmm0   # += src[i+1]
    vdivsd      %xmm1, %xmm0, %xmm0       # /= 3.0
    vmovsd      %xmm0, (%rcx,%rdi,8)      # dst[i]
    inc         %rdi
    dec         %r10
    jne         .Lp1s
.Lp1ve:
    cmp         %r9, %r11                 # any full 4-element blocks left?
    jae         .Lp2
.Lp1vl:
    vmovupd     (%rdx,%r11),    %ymm0     # src[i-1 .. i+2]
    vmovupd     8(%rdx,%r11),   %ymm1     # src[i   .. i+3]
    vmovupd     16(%rdx,%r11),  %ymm2     # src[i+1 .. i+4]
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vdivpd      %ymm3, %ymm0, %ymm0
    vmovupd     %ymm0, 8(%rcx,%r11)       # dst[i .. i+3]
    add         $32, %r11
    cmp         %r9, %r11
    jb          .Lp1vl

    # ================= pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ===============
    # src = B (%rcx), dst = A (%rdx)
    mov         %rsi, %rax
    sub         $2,  %rax                 # rax = m = n - 2
    mov         %rax, %r9
    shl         $3,  %r9                  # r9 = 8*m
    mov         %rax, %r10
    and         $3,  %r10                 # r10 = rem = m & 3
    mov         %r10, %r11
    shl         $3,  %r11                 # r11 = 8*rem
    mov         $1,  %rdi                 # first scalar index = 1
    test        %r10, %r10
    je          .Lp2ve
.Lp2s:
    vmovsd      (%rcx,%rdi,8),   %xmm0    # src[i]
    vaddsd      -8(%rcx,%rdi,8), %xmm0, %xmm0   # += src[i-1]
    vaddsd      8(%rcx,%rdi,8),  %xmm0, %xmm0   # += src[i+1]
    vdivsd      %xmm1, %xmm0, %xmm0       # /= 3.0
    vmovsd      %xmm0, (%rdx,%rdi,8)      # dst[i]
    inc         %rdi
    dec         %r10
    jne         .Lp2s
.Lp2ve:
    cmp         %r9, %r11                 # any full 4-element blocks left?
    jae         .Lpdone
.Lp2vl:
    vmovupd     (%rcx,%r11),    %ymm0     # src[i-1 .. i+2]
    vmovupd     8(%rcx,%r11),   %ymm1     # src[i   .. i+3]
    vmovupd     16(%rcx,%r11),  %ymm2     # src[i+1 .. i+4]
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vdivpd      %ymm3, %ymm0, %ymm0
    vmovupd     %ymm0, 8(%rdx,%r11)       # dst[i .. i+3]
    add         $32, %r11
    cmp         %r9, %r11
    jb          .Lp2vl

.Lpdone:
    dec         %r8
    jne         .Ltstep
    vzeroupper
    ret
