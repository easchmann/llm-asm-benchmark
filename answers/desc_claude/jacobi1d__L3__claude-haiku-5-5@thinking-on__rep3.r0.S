# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep is two sweeps (A->B, then B->A). The sweep direction is
# handled by swapping the source and destination pointers (r8, r9) after
# each sweep, so 2*tsteps sweeps are run in total.
#
# Each sweep is AVX (4 doubles per iteration) with a scalar tail. Within a
# sweep, the source and destination arrays are distinct, so vectorizing is
# safe. The sum is computed as (left + center) + right, and divided by 3.0,
# to match the rounding of a straightforward C implementation of the average.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    pushq %r13
    pushq %r14
    pushq %r15

    leaq  (%rdi,%rdi), %r13     # r13 = number of sweeps = 2*tsteps
    leaq  -5(%rsi), %r14        # r14 = last start index for a 4-wide vector (i <= n-5)
    leaq  -1(%rsi), %r15        # r15 = scalar loop bound (i < n-1)
    movq  %rdx, %r8             # r8  = source array (A)
    movq  %rcx, %r9             # r9  = destination array (B)

    movabsq $0x4008000000000000, %rax   # 3.0 as IEEE-754 double
    movq  %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3           # ymm3 = {3.0, 3.0, 3.0, 3.0}

sweep_loop:
    testq %r13, %r13
    jle   done

    movq  $1, %rax              # i = 1

    # ---- vector body: 4 interior elements per iteration ----
vloop:
    cmpq  %r14, %rax
    jg    vdone
    vmovupd -8(%r8,%rax,8), %ymm0     # src[i-1 .. i+2]
    vmovupd   (%r8,%rax,8), %ymm1     # src[i   .. i+3]
    vmovupd  8(%r8,%rax,8), %ymm2     # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0       # (left + center)
    vaddpd  %ymm2, %ymm0, %ymm0       # (left + center) + right
    vdivpd  %ymm3, %ymm0, %ymm0       # divide by 3.0
    vmovupd %ymm0, (%r9,%rax,8)       # dst[i .. i+3]
    addq  $4, %rax
    jmp   vloop
vdone:

    # ---- scalar tail ----
scalar_loop:
    cmpq  %r15, %rax
    jge   sweep_end
    vmovsd  -8(%r8,%rax,8), %xmm0
    vaddsd    (%r8,%rax,8), %xmm0, %xmm0
    vaddsd   8(%r8,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    incq  %rax
    jmp   scalar_loop

sweep_end:
    xchgq %r8, %r9              # swap source and destination
    decq  %r13
    jmp   sweep_loop

done:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
