.section .rodata
.align 8
one_third:
    .double 0.33333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Load arguments
    movq %rdi, %rbx          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B

    # Broadcast 1/3 to YMM3 (and XMM3)
    vmovsd one_third(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

outer_loop:
    # ---------- Loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    # Vectorized part (4 doubles per iteration)
    movq $1, %rax                    # i = 1
    movq %r12, %rcx
    subq $2, %rcx                    # rcx = n - 2
    shrq $2, %rcx                    # rcx = (n-2)/4
    testq %rcx, %rcx
    jz 1f                            # skip vector loop if count == 0

2:
    vmovupd -8(%r13,%rax,8), %ymm0   # A[i-1 .. i+2]
    vmovupd (%r13,%rax,8), %ymm1     # A[i .. i+3]
    vmovupd 8(%r13,%rax,8), %ymm2    # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)     # B[i .. i+3]
    addq $4, %rax
    decq %rcx
    jnz 2b

    # Scalar remainder for Loop 1
1:
    movq %r12, %rdx
    subq $2, %rdx                    # rdx = n-2 (last index to update)
    cmpq %rax, %rdx
    jl 3f                            # no scalar work if rax > n-2

4:
    vmovsd -8(%r13,%rax,8), %xmm0
    vaddsd (%r13,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r13,%rax,8), %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rax,8)
    incq %rax
    cmpq %rax, %rdx
    jge 4b

    # ---------- Loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
    # Vectorized part
3:
    movq $1, %rax
    movq %r12, %rcx
    subq $2, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz 5f

6:
    vmovupd -8(%r14,%rax,8), %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vmovupd 8(%r14,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz 6b

    # Scalar remainder for Loop 2
5:
    movq %r12, %rdx
    subq $2, %rdx
    cmpq %rax, %rdx
    jl 7f

8:
    vmovsd -8(%r14,%rax,8), %xmm0
    vaddsd (%r14,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r14,%rax,8), %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    cmpq %rax, %rdx
    jge 8b

    # Next time step
7:
    decq %rbx
    jnz outer_loop

    # Restore registers and return
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
