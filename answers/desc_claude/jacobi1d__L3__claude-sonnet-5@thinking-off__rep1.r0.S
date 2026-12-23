# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# for t in 0..tsteps:
#   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0

.text
.globl jacobi1d
.type jacobi1d,@function
jacobi1d:
    cmp $1, %rsi
    jl .Ldone_all
    cmp $3, %rsi
    jl .Ldone_all

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r8          # r8 = tsteps counter
    mov %rsi, %r9          # r9 = n
    mov %rdx, %r10         # r10 = A
    mov %rcx, %r11         # r11 = B

    # count = n-2 (number of interior elements), stored in r12
    lea -2(%r9), %r12
    cmp $0, %r12
    jle .Lrestore_done

    vmovsd .Lthird(%rip), %xmm0   # xmm0 = 1/3 (scalar, will broadcast)
    vbroadcastsd .Lthird(%rip), %ymm15   # ymm15 = {1/3 x4}

    test %r8, %r8
    jle .Lrestore_done

.Ltime_loop:
    # ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ----
    mov $1, %r13            # i = 1
    mov %r12, %r14          # remaining count = n-2
    # process 4 doubles at a time while r14 >= 4
.Lphase1_vec:
    cmp $4, %r14
    jl .Lphase1_scalar
    # load A[i-1..i+2] region: need A[i-1], A[i], A[i+1] for i..i+3
    # left = A[i-1 .. i+2]  (4 doubles starting at i-1)
    # mid  = A[i   .. i+3]
    # right= A[i+1 .. i+4]
    vmovupd -8(%r10,%r13,8), %ymm1   # A[i-1..i+2]
    vmovupd (%r10,%r13,8), %ymm2     # A[i..i+3]
    vmovupd 8(%r10,%r13,8), %ymm3    # A[i+1..i+4]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r13,8)
    add $4, %r13
    sub $4, %r14
    jmp .Lphase1_vec

.Lphase1_scalar:
    test %r14, %r14
    jz .Lphase1_done
.Lphase1_scalar_loop:
    vmovsd -8(%r10,%r13,8), %xmm1
    vmovsd (%r10,%r13,8), %xmm2
    vmovsd 8(%r10,%r13,8), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%r13,8)
    inc %r13
    dec %r14
    jnz .Lphase1_scalar_loop
.Lphase1_done:

    # ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ----
    mov $1, %r13
    mov %r12, %r14
.Lphase2_vec:
    cmp $4, %r14
    jl .Lphase2_scalar
    vmovupd -8(%r11,%r13,8), %ymm1
    vmovupd (%r11,%r13,8), %ymm2
    vmovupd 8(%r11,%r13,8), %ymm3
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%r13,8)
    add $4, %r13
    sub $4, %r14
    jmp .Lphase2_vec

.Lphase2_scalar:
    test %r14, %r14
    jz .Lphase2_done
.Lphase2_scalar_loop:
    vmovsd -8(%r11,%r13,8), %xmm1
    vmovsd (%r11,%r13,8), %xmm2
    vmovsd 8(%r11,%r13,8), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%r10,%r13,8)
    inc %r13
    dec %r14
    jnz .Lphase2_scalar_loop
.Lphase2_done:

    dec %r8
    jnz .Ltime_loop

.Lrestore_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx

.Ldone_all:
    ret

.section .rodata
.align 8
.Lthird:
    .double 0.33333333333333331483

.size jacobi1d, .-jacobi1d
