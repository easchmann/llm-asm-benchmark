    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rbx             # m
    movq %rsi, %r12             # n
    movq %rdx, %r13             # A
    movq %rcx, %r14             # s
    movq %r8, %r15              # q
    movq %r9, %r10              # p
    movq 16(%rbp), %r11         # r

    # zero s[0..m-1]
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax             # j = 0
.Lzero_loop:
    cmpq %rbx, %rax
    jge .Lzero_done
    leaq 4(%rax), %rdx
    cmpq %rdx, %rbx
    jl .Lzero_scalar
    vmovupd %ymm0, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lzero_loop
.Lzero_scalar:
    vmovsd %xmm0, (%r14,%rax,8)
    incq %rax
    cmpq %rbx, %rax
    jl .Lzero_scalar
.Lzero_done:

    # outer loop over i
    xorl %r8d, %r8d             # i = 0
.Louter:
    cmpq %r12, %r8
    jge .Ldone

    # row base: A + i*m*8
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r13,%rax,8), %r9

    # r_i broadcast
    vmovsd (%r11,%r8,8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    # zero accumulators
    vxorpd %ymm7, %ymm7, %ymm7
    vxorpd %xmm8, %xmm8, %xmm8

    # inner loop over j
    xorl %ecx, %ecx             # j = 0
.Linner:
    cmpq %rbx, %rcx
    jge .Linner_done
    leaq 4(%rcx), %rdx
    cmpq %rdx, %rbx
    jl .Linner_scalar

    # 4 doubles at a time
    vmovupd (%r9,%rcx,8), %ymm1     # A_vec
    vmovupd (%r10,%rcx,8), %ymm2     # p_vec
    vmulpd %ymm1, %ymm2, %ymm3       # A * p
    vaddpd %ymm3, %ymm7, %ymm7       # q_vec += A*p

    vmovupd (%r14,%rcx,8), %ymm4     # s_vec
    vmulpd %ymm6, %ymm1, %ymm5       # r_i * A
    vaddpd %ymm5, %ymm4, %ymm4       # s_vec += r_i*A
    vmovupd %ymm4, (%r14,%rcx,8)     # store s_vec

    addq $4, %rcx
    jmp .Linner

.Linner_scalar:
    # scalar remainder
.Linner_scalar_loop:
    cmpq %rbx, %rcx
    jge .Linner_scalar_done
    vmovsd (%r9,%rcx,8), %xmm1       # A[i*m+j]
    vmovsd (%r14,%rcx,8), %xmm2      # s[j]
    vmulsd %xmm6, %xmm1, %xmm3       # r_i * A
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%rcx,8)      # s[j] update

    vmovsd (%r10,%rcx,8), %xmm3      # p[j]
    vmulsd %xmm1, %xmm3, %xmm4       # A * p[j]
    vaddsd %xmm4, %xmm8, %xmm8       # q scalar accumulate

    incq %rcx
    jmp .Linner_scalar_loop
.Linner_scalar_done:
    jmp .Linner_done

.Linner_done:
    # horizontal sum ymm7 -> xmm0
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm0       # sum of 4 doubles
    vaddsd %xmm8, %xmm0, %xmm0       # add scalar tail
    vmovsd %xmm0, (%r15,%r8,8)       # q[i] = sum

    incq %r8
    jmp .Louter

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
