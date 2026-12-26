.text
.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Parameters:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
    # stack: 56(%rsp) = r (after 6 pushes)
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A (row pointer)
    movq %rcx, %r14          # s
    movq %r8, %r15           # q
    movq %r9, %rbp           # p
    movq 56(%rsp), %r8      # r pointer

    # Zero out s[0..m-1]
    vxorps %ymm0, %ymm0, %ymm0
    xorl %r11d, %r11d        # index = 0
    movq %rbx, %rax          # remaining columns = m
.Lzero_vec:
    cmpq $4, %rax
    jl .Lzero_tail
    vmovupd %ymm0, (%r14,%r11,8)
    addq $4, %r11
    subq $4, %rax
    jmp .Lzero_vec
.Lzero_tail:
    testq %rax, %rax
    je .Lzero_done
.Lzero_tail_loop:
    movsd %xmm0, (%r14,%r11,8)
    incq %r11
    decq %rax
    jnz .Lzero_tail_loop
.Lzero_done:

    # Main row loop over i = 0..n-1
.Lrow_loop:
    testq %r12, %r12
    jle .Ldone

    # dot accumulator = 0
    vxorps %ymm0, %ymm0, %ymm0

    # Load r[i] and broadcast it
    vmovsd (%r8), %xmm5
    vbroadcastsd %xmm5, %ymm6

    # Process columns
    movq %rbx, %r10          # remaining columns = m
    xorl %r11d, %r11d        # column index j = 0

.Lcol_vec:
    cmpq $4, %r10
    jl .Lcol_tail

    vmovupd (%r13,%r11,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rbp,%r11,8), %ymm2    # p[j..j+3]
    vmovupd (%r14,%r11,8), %ymm3    # s[j..j+3]

    vfmadd231pd %ymm2, %ymm1, %ymm0  # dot += A * p
    vfmadd231pd %ymm6, %ymm1, %ymm3  # s += r_i * A
    vmovupd %ymm3, (%r14,%r11,8)

    addq $4, %r11
    subq $4, %r10
    jmp .Lcol_vec

.Lcol_tail:
    testq %r10, %r10
    je .Lcol_done
.Lcol_tail_loop:
    vmovsd (%r13,%r11,8), %xmm1      # Aij
    vmovsd (%rbp,%r11,8), %xmm2      # pj
    vfmadd231sd %xmm2, %xmm1, %xmm0  # dot += Aij * pj

    vmovsd (%r14,%r11,8), %xmm3      # s[j]
    vfmadd231sd %xmm1, %xmm5, %xmm3  # s[j] += r_i * Aij
    vmovsd %xmm3, (%r14,%r11,8)

    incq %r11
    decq %r10
    jnz .Lcol_tail_loop

.Lcol_done:

    # Horizontal sum of dot accumulator -> q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15)             # store q[i]

    # Advance A pointer by m*8
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %r13

    # Advance r and q pointers
    addq $8, %r8
    addq $8, %r15

    # Decrement row count
    decq %r12
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
