.text
.globl bicg
.type bicg, @function
bicg:
    movq 8(%rsp), %r10          # r10 = r (7th arg, passed on stack)

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12             # m
    movq %rsi, %r13             # n
    movq %rdx, %r14             # A
    movq %rcx, %r15             # s
    movq %r8,  %rbx             # q
    movq %r9,  %rbp             # p

    movq %r12, %r8
    andq $-4, %r8                # r8 = m rounded down to a multiple of 4

    # zero s[0 .. m-1]
    xorq %rax, %rax
.Lzero_s:
    cmpq %r12, %rax
    jge .Lzero_done
    movq $0, (%r15,%rax,8)
    incq %rax
    jmp .Lzero_s
.Lzero_done:

    xorq %r9, %r9                 # i = 0
.Lrow_loop:
    cmpq %r13, %r9
    jge .Ldone

    movq %r9, %rax
    imulq %r12, %rax              # i*m
    leaq (%r14,%rax,8), %rsi      # rowptr = A + i*m*8

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rcx, %rcx

.Ldot_vec_loop:
    cmpq %r8, %rcx
    jge .Ldot_vec_done
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rbp,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    jmp .Ldot_vec_loop
.Ldot_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ldot_scalar_loop:
    cmpq %r12, %rcx
    jge .Ldot_scalar_done
    vmovsd (%rsi,%rcx,8), %xmm1
    vmovsd (%rbp,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .Ldot_scalar_loop
.Ldot_scalar_done:
    vmovsd %xmm0, (%rbx,%r9,8)    # q[i] = sum

    vmovsd (%r10,%r9,8), %xmm3    # r[i]
    vbroadcastsd %xmm3, %ymm3

    xorq %rcx, %rcx
.Laxpy_vec_loop:
    cmpq %r8, %rcx
    jge .Laxpy_vec_done
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .Laxpy_vec_loop
.Laxpy_vec_done:
.Laxpy_scalar_loop:
    cmpq %r12, %rcx
    jge .Laxpy_scalar_done
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%r15,%rcx,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%rcx,8)
    incq %rcx
    jmp .Laxpy_scalar_loop
.Laxpy_scalar_done:

    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
