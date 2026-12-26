.globl gemver
.text

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp          # alignment + temp space (will adjust)

    # Save arguments
    movq %rdi, %rbx         # n
    movq %rcx, %r12         # A
    movq %r8, %r13          # u1
    movq %r9, %r14          # v1
    movq 16(%rbp), %r10     # u2
    movq 24(%rbp), %r11     # v2
    movq 32(%rbp), %rcx     # w
    movq 40(%rbp), %rdx     # x
    movq 48(%rbp), %r8      # y
    movq 56(%rbp), %r9      # z

    # Move alpha and beta to stable registers
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Allocate two temp arrays of size n*8, 32-byte aligned
    movq %rbx, %rax
    shlq $3, %rax           # n*8
    movq %rax, %r15         # keep size
    subq %rax, %rsp         # tmp1
    andq $-32, %rsp         # align to 32 bytes
    movq %rsp, %rdi         # tmp1 pointer
    subq %rax, %rsp         # tmp2
    andq $-32, %rsp
    movq %rsp, %rsi         # tmp2 pointer

    # ============ Phase 1: A += u1*v1^T + u2*v2^T ============
    xorq %rcx, %rcx         # i = 0
outer_A:
    cmpq %rbx, %rcx
    jge end_outer_A

    # Compute row pointers
    movq %rcx, %rax
    imulq %rbx, %rax        # i*n
    shlq $3, %rax           # *8
    leaq (%r12,%rax), %r15  # row base

    # Load u1[i], u2[i]
    vmovsd (%r13,%rcx,8), %xmm0
    vmovsd (%r10,%rcx,8), %xmm1
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorq %rdx, %rdx         # j = 0
inner_A_vec:
    leaq 4(%rdx), %rax
    cmpq %rax, %rbx
    jl inner_A_rem

    # load v1[j..j+4], v2[j..j+4]
    vmovupd (%r14,%rdx,8), %ymm4
    vmovupd (%r11,%rdx,8), %ymm5

    # compute contrib = u1_i*v1 + u2_i*v2
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6

    # load A[row + j..j+4], add, store
    vmovupd (%r15,%rdx,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rdx,8)

    addq $4, %rdx
    jmp inner_A_vec

inner_A_rem:
    cmpq %rbx, %rdx
    jge end_inner_A
    # scalar remainder
    vmovsd (%r14,%rdx,8), %xmm4
    vmovsd (%r11,%rdx,8), %xmm5
    vmulpd %xmm2, %xmm4, %xmm6
    vmulpd %xmm3, %xmm5, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd (%r15,%rdx,8), %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%r15,%rdx,8)
    incq %rdx
    jmp inner_A_rem

end_inner_A:
    incq %rcx
    jmp outer_A
end_outer_A:

    # ============ Phase 2: compute tmp = A^T * y ============
    xorq %rcx, %rcx         # j = 0
outer_T:
    cmpq %rbx, %rcx
    jge end_outer_T

    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)  # tmp[j]=0

    xorq %rdx, %rdx         # i = 0
inner_T:
    cmpq %rbx, %rdx
    jge end_inner_T

    # A[i*n + j]
    movq %rdx, %rax
    imulq %rbx, %rax
    addq %rcx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %rax
    vmovsd (%rax), %xmm0
    vmovsd (%r8,%rdx,8), %xmm1
    vmulpd %xmm1, %xmm0, %xmm0
    vmovsd (%rdi,%rcx,8), %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)

    incq %rdx
    jmp inner_T
end_inner_T:
    incq %rcx
    jmp outer_T
end_outer_T:

    # update x += beta*tmp + z
    xorq %rcx, %rcx         # j = 0
update_x:
    cmpq %rbx, %rcx
    jge end_update_x

    vmovsd (%rdx,%rcx,8), %xmm0    # x[j]
    vmovsd (%rdi,%rcx,8), %xmm1    # tmp[j]
    vmulsd %xmm9, %xmm1, %xmm1     # beta*tmp[j]
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd (%r9,%rcx,8), %xmm1     # z[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rcx,8)

    incq %rcx
    jmp update_x
end_update_x:

    # ============ Phase 3: w += alpha * A * x_new ============
    xorq %rcx, %rcx         # i = 0
outer_W:
    cmpq %rbx, %rcx
    jge end_outer_W

    # dot product row i with x
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator

    # row base
    movq %rcx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %r15

    xorq %rdx, %rdx         # j = 0
inner_W_vec:
    leaq 4(%rdx), %rax
    cmpq %rax, %rbx
    jl inner_W_rem

    vmovupd (%r15,%rdx,8), %ymm1
    vmovupd (%rdx,%rdx,8), %ymm2   # x[j..j+4]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rdx
    jmp inner_W_vec

inner_W_rem:
    cmpq %rbx, %rdx
    jge end_inner_W

    vmovsd (%r15,%rdx,8), %xmm1
    vmovsd (%rdx,%rdx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp inner_W_rem

end_inner_W:
    # horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # sum is in low double

    # w[i] += alpha * sum
    vmovsd (%rcx,%rcx,8), %xmm1   # w[i] (careful: rcx is i)
    movq 32(%rbp), %rax
    vmovsd (%rax,%rcx,8), %xmm1   # w[i]
    vmulsd %xmm8, %xmm0, %xmm0    # alpha*sum
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax,%rcx,8)

    incq %rcx
    jmp outer_W
end_outer_W:

    # Cleanup
    leaq -40(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
