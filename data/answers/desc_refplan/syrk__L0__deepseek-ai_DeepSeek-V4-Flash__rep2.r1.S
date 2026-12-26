.globl syrk
.text

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13          # n
    movq %rsi, %r14          # m
    movq %rdx, %r15          # C
    movq %rcx, %r12          # A

    # rbx = m & ~3  (number of 4-element chunks)
    movq %r14, %rbx
    andq $-4, %rbx

    # r9 = C (current row)
    movq %r15, %r9

    # r11 = i
    xorq %r11, %r11

row_outer:
    cmpq %r13, %r11
    jge done

    # r8 = row i of A = A + i*m*8
    movq %r12, %r8
    movq %r11, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r8

    # r10 = A (row j=0)
    movq %r12, %r10

    # rdi = j
    xorq %rdi, %rdi

col_outer:
    cmpq %r11, %rdi
    jg next_row

    # compute dot product: sum_{k=0}^{m-1} A[i][k]*A[j][k]
    vxorpd %ymm2, %ymm2, %ymm2
    xorq %rax, %rax

    # vector part
    cmpq $0, %rbx
    je scalar_part
vector_loop:
    cmpq %rbx, %rax
    jge scalar_part
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    jmp vector_loop

scalar_part:
    # reduce ymm2 to scalar in xmm5
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovapd %xmm2, %xmm5   # xmm5 = dot from vector part

    # scalar tail
    cmpq %r14, %rax
    jge update_c
tail_loop:
    cmpq %r14, %rax
    jge update_c
    vmovsd (%r8,%rax,8), %xmm6
    vmovsd (%r10,%rax,8), %xmm7
    vmulsd %xmm6, %xmm7, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    incq %rax
    jmp tail_loop

update_c:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%r9,%rdi,8), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6    # beta * C[i][j]
    vmulsd %xmm0, %xmm5, %xmm7    # alpha * dot
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r9,%rdi,8)

    incq %rdi

    # update r10 to A + j*m*8
    movq %r12, %r10
    movq %rdi, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r10

    jmp col_outer

next_row:
    # r9 += 8*n
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r9
    incq %r11
    jmp row_outer

done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
