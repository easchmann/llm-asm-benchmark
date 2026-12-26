.section .text
.globl atax
.type atax, @function
atax:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12   # m
    movq %rsi, %r13   # n
    movq %rdx, %r14   # A
    movq %rcx, %r15   # x
    movq %r8, %rbx    # y
    movq %r9, %rbp    # tmp

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
    movq %r13, %r8
    andq $-4, %r8             # n_vec = n & ~3
.Lzero_vec:
    cmpq %r8, %rax
    jge .Lzero_scl
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_scl:
    cmpq %r13, %rax
    jge .Lzero_done
    movq $0, (%rbx,%rax,8)
    incq %rax
    jmp .Lzero_scl
.Lzero_done:

    movq %r13, %r10
    shlq $3, %r10             # stride_A = n * 8
    movq %r14, %r11           # row_ptr = A
    xorq %rcx, %rcx           # i = 0

.Louter:
    # tmp[i] = dot(row_ptr, x)
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rax, %rax
.Ldot_vec:
    cmpq %r8, %rax
    jge .Ldot_scl
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r15,%rax,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    jmp .Ldot_vec
.Ldot_scl:
    cmpq %r13, %rax
    jge .Ldot_hsum
    movsd (%r11,%rax,8), %xmm2
    mulsd (%r15,%rax,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .Ldot_scl
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rcx,8)

    # y += A[i][:] * tmp[i]
    vbroadcastsd (%rbp,%rcx,8), %ymm4
    xorq %rax, %rax
.Ly_vec:
    cmpq %r8, %rax
    jge .Ly_scl
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rbx,%rax,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Ly_vec
.Ly_scl:
    cmpq %r13, %rax
    jge .Ly_done
    movsd (%r11,%rax,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%rbx,%rax,8), %xmm5
    movsd %xmm5, (%rbx,%rax,8)
    incq %rax
    jmp .Ly_scl
.Ly_done:

    addq %r10, %r11
    incq %rcx
    cmpq %r12, %rcx
    jl .Louter

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
