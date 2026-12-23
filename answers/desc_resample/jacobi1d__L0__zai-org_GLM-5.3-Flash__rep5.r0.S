# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# for (t = 0; t < tsteps; t++) {
#   for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#   for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
# }
#
# Vectorized (AVX, 4 doubles/iter) over blocks whose last stored element
# index (i+3) is <= n-2, scalar SSE2 tail for the remaining elements.
# All loads stay within A[0..n-1] / B[0..n-1]; boundaries untouched.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    push %rbx
    vmovapd const3(%rip), %ymm4      # ymm4 = {3.0,3.0,3.0,3.0}; xmm4 = 3.0

.Ltloop:
    # ---------------- pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0 -------------
    movq %rdx, %rbx                  # rbx = &A[i-1], i = 1
    leaq 8(%rcx), %r8                # r8  = &B[i],   i = 1
    leaq -32(%rcx,%rsi,8), %r9       # r9  = B + 8*(n-4)  (vector limit, exclusive)
    cmpq %r9, %r8
    jae .Ls1_entry                   # no full 4-wide block fits
.Lv1:
    vmovupd (%rbx), %ymm0            # A[i-1 .. i+2]
    vmovupd 8(%rbx), %ymm1           # A[i   .. i+3]
    vmovupd 16(%rbx), %ymm2          # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0       # (A[i-1] + A[i])
    vaddpd %ymm2, %ymm0, %ymm0       # + A[i+1]
    vdivpd %ymm4, %ymm0, %ymm0       # / 3.0
    vmovupd %ymm0, (%r8)             # B[i .. i+3]
    addq $32, %rbx
    addq $32, %r8
    cmpq %r9, %r8
    jb .Lv1
.Ls1_entry:
    leaq -16(%rcx,%rsi,8), %r9       # r9 = &B[n-2] (last element to write)
    cmpq %r9, %r8
    ja .Lpass2
.Ls1:
    movsd (%rbx), %xmm0              # A[i-1]
    movsd 8(%rbx), %xmm1             # A[i]
    movsd 16(%rbx), %xmm2            # A[i+1]
    addsd %xmm1, %xmm0               # (A[i-1] + A[i])
    addsd %xmm2, %xmm0               # + A[i+1]
    divsd %xmm4, %xmm0               # / 3.0
    movsd %xmm0, (%r8)               # B[i]
    addq $8, %rbx
    addq $8, %r8
    cmpq %r9, %r8
    jbe .Ls1

.Lpass2:
    # ---------------- pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0 -------------
    movq %rcx, %rbx                  # rbx = &B[i-1], i = 1
    leaq 8(%rdx), %r8                # r8  = &A[i],   i = 1
    leaq -32(%rdx,%rsi,8), %r9       # r9  = A + 8*(n-4)  (vector limit, exclusive)
    cmpq %r9, %r8
    jae .Ls2_entry
.Lv2:
    vmovupd (%rbx), %ymm0            # B[i-1 .. i+2]
    vmovupd 8(%rbx), %ymm1           # B[i   .. i+3]
    vmovupd 16(%rbx), %ymm2          # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)             # A[i .. i+3]
    addq $32, %rbx
    addq $32, %r8
    cmpq %r9, %r8
    jb .Lv2
.Ls2_entry:
    leaq -16(%rdx,%rsi,8), %r9       # r9 = &A[n-2]
    cmpq %r9, %r8
    ja .Ltdone
.Ls2:
    movsd (%rbx), %xmm0              # B[i-1]
    movsd 8(%rbx), %xmm1             # B[i]
    movsd 16(%rbx), %xmm2            # B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (%r8)               # A[i]
    addq $8, %rbx
    addq $8, %r8
    cmpq %r9, %r8
    jbe .Ls2

.Ltdone:
    decq %rdi                        # --tsteps
    jne .Ltloop

    vzeroupper
    pop %rbx
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
const3:
    .double 3.0, 3.0, 3.0, 3.0
    .text
