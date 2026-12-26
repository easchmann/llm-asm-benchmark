.section .text
.globl trmm
.type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    vbroadcastsd %xmm0, %ymm0   # broadcast alpha to all 4 lanes of ymm0

    leaq (,%r12,8), %r8       # A_row_stride = m * 8
    leaq (,%r13,8), %r9       # B_row_stride = n * 8

    xorq %rbx, %rbx           # i = 0

.Louter_loop:
    cmpq %rbx, %r12
    jge .Louter_done          # if i >= m, exit

    # A_start = A + i*8 + (i+1)*A_row_stride
    leaq (%r14,%rbx,8), %rsi
    movq %rbx, %rax
    imulq %r8, %rax
    addq %r8, %rax
    addq %rax, %rsi

    # B_row_start = B + (i+1)*B_row_stride
    movq %rbx, %rax
    imulq %r9, %rax
    addq %r9, %rax
    addq %r15, %rax
    movq %rax, %rdi

    # B_i_base = B + i*B_row_stride
    movq %rbx, %rax
    imulq %r9, %rax
    addq %r15, %rax
    movq %rax, %r10

    xorq %rdx, %rdx           # j0 = 0

.Lmiddle_loop:
    movq %r13, %rax
    andq $-4, %rax            # rax = n & ~3 (largest multiple of 4 <= n)
    cmpq %rax, %rdx           # compare j0 with n_rounded_down
    jae .Lscalar_loop         # if j0 >= n_rounded_down, go to scalar remainder

    # Vectorized column chunk (4 columns)
    movq %rsi, %r11           # A_ptr = A_start
    leaq (%rdi,%rdx,8), %rax  # B_ptr = B_row_start + j0*8
    vxorpd %ymm4, %ymm4, %ymm4  # accumulator = 0

    movq %r12, %rcx
    subq %rbx, %rcx
    subq $1, %rcx             # rcx = m - i - 1
    jle .Linner_done

.Linner_loop:
    vbroadcastsd (%r11), %ymm1      # broadcast A[k][i]
    vmovupd (%rax), %ymm2           # load B[k][j0:j0+4]
    vmulpd %ymm1, %ymm2, %ymm2      # multiply
    vaddpd %ymm2, %ymm4, %ymm4      # accumulate
    addq %r8, %r11                  # A_ptr += A_row_stride
    addq %r9, %rax                  # B_ptr += B_row_stride
    decq %rcx
    jne .Linner_loop

.Linner_done:
    vmovupd (%r10,%rdx,8), %ymm3    # load B[i][j0:j0+4]
    vaddpd %ymm3, %ymm4, %ymm4      # add original B
    vmulpd %ymm0, %ymm4, %ymm4      # scale by alpha
    vmovupd %ymm4, (%r10,%rdx,8)    # store result

    addq $4, %rdx
    jmp .Lmiddle_loop

.Lscalar_loop:
    cmpq %rdx, %r13
    jge .Louter_next        # if j >= n, done with columns

.Lscalar_loop_body:
    movq %rsi, %r11         # A_ptr = A_start
    leaq (%rdi,%rdx,8), %rax  # B_ptr = B_row_start + j*8
    vxorpd %xmm4, %xmm4, %xmm4  # accumulator = 0

    movq %r12, %rcx
    subq %rbx, %rcx
    subq $1, %rcx             # rcx = m - i - 1
    jle .Lscalar_inner_done

.Lscalar_inner_loop:
    vmovsd (%r11), %xmm1      # load A[k][i]
    vmovsd (%rax), %xmm2      # load B[k][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    addq %r8, %r11
    addq %r9, %rax
    decq %rcx
    jne .Lscalar_inner_loop

.Lscalar_inner_done:
    vmovsd (%r10,%rdx,8), %xmm3   # load B[i][j]
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4    # scale by alpha (xmm0 holds alpha)
    vmovsd %xmm4, (%r10,%rdx,8)   # store result

    incq %rdx
    cmpq %rdx, %r13
    jl .Lscalar_loop_body

.Louter_next:
    incq %rbx
    jmp .Louter_loop

.Louter_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmm, .-trmm
