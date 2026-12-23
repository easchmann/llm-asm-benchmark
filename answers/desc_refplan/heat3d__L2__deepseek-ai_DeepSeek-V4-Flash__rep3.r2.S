    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # rdi = 2*tsteps (half-steps)
    addq %rdi, %rdi

    # Load 0.125 into all lanes of ymm15
    movq $0x3FB0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # r15 = 8*n*n (bytes per i-plane)
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15

    # n in rsi, we'll need n-2 for loop bounds
    leaq -2(%rsi), %r11

.half_step_loop:
    xchgq %rdx, %rcx  # swap src/dst for this half-step

    # i loop: r8 from 1 to n-2
    movq $1, %r8
.i_loop:
    cmpq %r11, %r8
    jg .next_half

    # rax = 8*i*n (base offset for row i)
    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax

    # j loop: r9 from 1 to n-2
    movq $1, %r9
.j_loop:
    cmpq %r11, %r9
    jg .next_i

    # Offset for line (i,j,0) = rax + 8*j*n
    movq %rax, %rbx
    movq %r9, %r10
    imulq %rsi, %r10
    shlq $3, %r10
    addq %r10, %rbx

    # Source and destination line pointers
    leaq (%rdx,%rbx), %r13   # src line (i,j,0)
    leaq (%rcx,%rbx), %r14   # dst line (i,j,0)

    # Computed line pointers
    movq %r13, %rbp
    addq %r15, %rbp          # i+1 line
    movq %r13, %r12
    subq %r15, %r12          # i-1 line

    movq %rsi, %rax
    shlq $3, %rax            # 8*n
    movq %r13, %rbx
    subq %rax, %rbx          # j-1 line
    movq %r13, %rcx
    addq %rax, %rcx          # j+1 line

    # End of vector loop over k: 1 + floor((n-3)/4)*4
    movq %rsi, %r10
    subq $3, %r10            # n-3
    andq $-4, %r10
    addq $1, %r10            # vector end k (exclusive)
    movq $1, %r10            # but we need k starting at 1, so set it here

    # Wait - I stored r10 as vector end, that's wrong. Let me use different regs.
    # Use r10 for k counter, keep vector end in rax
    movq %rsi, %rax
    subq $3, %rax
    andq $-4, %rax
    addq $1, %rax            # vector end k (exclusive)
    movq $1, %r10            # k starts at 1

.vec_loop:
    cmpq %rax, %r10
    jge .scalar_loop

    # Load center and neighbors
    vmovupd (%r13,%r10,8), %ymm0   # c
    vmovupd (%rbp,%r10,8), %ymm1   # i+1
    vmovupd (%r12,%r10,8), %ymm2   # i-1
    vmovupd (%rcx,%r10,8), %ymm3   # j+1
    vmovupd (%rbx,%r10,8), %ymm4   # j-1
    vmovupd (%r13,%r10,8), %ymm5   # will hold k+1 (need shift)
    vmovupd -8(%r13,%r10,8), %ymm6 # k-1

    # Load k+1 properly
    vmovupd 8(%r13,%r10,8), %ymm7  # k+1 (actually at k+1 position)

    # Compute d_i = (i+1) - 2c + (i-1)
    vaddpd %ymm1, %ymm2, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1

    # Compute d_j = (j+1) - 2c + (j-1)
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3

    # Compute d_k = (k+1) - 2c + (k-1)
    vaddpd %ymm7, %ymm6, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7

    # result = c + 0.125 * (d_i + d_j + d_k)
    vaddpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm7, %ymm1, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)

    addq $4, %r10
    jmp .vec_loop

.scalar_loop:
    cmpq %r11, %r10   # r11 = n-2, loop while k < n-2
    jge .next_j

    # Scalar computation for one k
    movsd (%r13,%r10,8), %xmm0   # c
    movsd (%rbp,%r10,8), %xmm1   # i+1
    movsd (%r12,%r10,8), %xmm2   # i-1
    movsd (%rcx,%r10,8), %xmm3   # j+1
    movsd (%rbx,%r10,8), %xmm4   # j-1
    movsd 8(%r13,%r10,8), %xmm5  # k+1
    movsd -8(%r13,%r10,8), %xmm6 # k-1

    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1          # d_i

    addsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3          # d_j

    addsd %xmm6, %xmm5
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm5          # d_k

    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%r10,8)

    incq %r10
    jmp .scalar_loop

.next_j:
    incq %r9
    jmp .j_loop

.next_i:
    incq %r8
    jmp .i_loop

.next_half:
    decq %rdi
    jnz .half_step_loop

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size heat3d, .-heat3d
