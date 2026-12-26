/* x86-64 assembly implementation of gemm */
/* C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k] * B[k][j] */

.text
.globl gemm
gemm:
    # prologue
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # arguments
    movq %rdi, %rbx    # ni
    movq %rsi, %r12    # nj
    movq %rdx, %r13    # nk
    movq %rcx, %r14    # C
    movq %r8, %r15     # A
    movq %r9, %r10     # B

    # save alpha and beta
    vmovapd %xmm0, %xmm8        # alpha (scalar, use low 64 bits)
    vbroadcastsd %xmm1, %ymm9   # beta (vector broadcast)

    # stride for B rows = nj * 8 bytes
    movq %r12, %rdx
    shlq $3, %rdx              # rdx = nj * 8

    testq %rbx, %rbx
    jz .Lend                  # ni == 0 -> nothing to do

.Li_loop:
    # limit for vector processing: nj - 4 (signed)
    movq %r12, %r9
    subq $4, %r9              # r9 = nj - 4

    xorl %r11d, %r11d         # j = 0

    cmpq %r9, %r11
    jg .Lscalar_tail          # if j > nj-4 -> use scalar tail

.Lvector_loop:
    # load and scale C[i][j..j+3] = beta * C[i][j..j+3]
    vmovupd (%r14,%r11,8), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0   # ymm0 = beta * C

    # pointers for k loop
    movq %r15, %rax            # pA = A[i][0]
    leaq (%r10,%r11,8), %rbp   # pB = B[0][j]
    xorl %ecx, %ecx            # k = 0

.Lk_loop:
    cmpq %r13, %rcx
    jge .Lk_end                # k >= nk -> done this block

    vmovsd (%rax), %xmm1       # a = A[i][k]
    vmulsd %xmm8, %xmm1, %xmm1 # s = alpha * a
    vbroadcastsd %xmm1, %ymm2  # ymm2 = (s,s,s,s)

    vmovupd (%rbp), %ymm3      # load 4 doubles from B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3 # b_vec * s
    vaddpd %ymm3, %ymm0, %ymm0 # acc += b_vec * s

    addq $8, %rax              # pA++
    addq %rdx, %rbp            # pB += nj*8 (next row of B)
    incq %rcx
    jmp .Lk_loop

.Lk_end:
    vmovupd %ymm0, (%r14,%r11,8)  # store result
    addq $4, %r11             # j += 4
    cmpq %r9, %r11
    jle .Lvector_loop         # if j <= nj-4, continue vector loop

.Lscalar_tail:
    cmpq %r12, %r11
    jge .Lnext_i              # j >= nj -> row done

.Lscalar_loop:
    # scalar element C[i][j]
    vmovsd (%r14,%r11,8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0 # acc = beta * C[i][j]

    movq %r15, %rax
    leaq (%r10,%r11,8), %rbp
    xorl %ecx, %ecx

.Lscalar_k_loop:
    cmpq %r13, %rcx
    jge .Lscalar_k_end

    vmovsd (%rax), %xmm1       # a
    vmulsd %xmm8, %xmm1, %xmm1 # s = alpha * a
    vmovsd (%rbp), %xmm3       # b
    vmulsd %xmm1, %xmm3, %xmm3 # b * s
    vaddsd %xmm3, %xmm0, %xmm0 # acc += b * s

    addq $8, %rax
    addq %rdx, %rbp
    incq %rcx
    jmp .Lscalar_k_loop

.Lscalar_k_end:
    vmovsd %xmm0, (%r14,%r11,8)
    incq %r11
    cmpq %r12, %r11
    jl .Lscalar_loop

.Lnext_i:
    # move to next row of C and A
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r14            # C += nj*8

    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r15            # A += nk*8

    decq %rbx                  # i--
    jnz .Li_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
