    .text
    .globl gemm
    .type gemm, @function
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Preserve essential values in callee-saved registers
    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %rbx          # rbx = nk (to free up rdx for other uses)

    # i = 0
    xorq %r12, %r12          # r12 = i

.Li_loop:
    cmpq %rdi, %r12
    jge .Ldone

    # Compute base pointers for row i
    # r13 = C + i*nj*8
    movq %r12, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%rcx,%rax), %r13   # r13 = C + i*nj*8

    # r14 = A + i*nk*8
    movq %r12, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r14   # r14 = A + i*nk*8

    # Phase A: C[i][j] *= beta for all j
    xorq %rsi, %rsi          # j = 0
    movq %r13, %rdx          # C_i pointer

    vbroadcastsd %xmm1, %ymm2   # beta broadcast

    # Vector loop: j+4 <= nj
.Lscale_vec:
    leaq 4(%rsi), %r10
    cmpq %r10, %rbp
    jl .Lscale_tail          # fewer than 4 left

    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)

    addq $32, %rdx
    addq $4, %rsi
    jmp .Lscale_vec

.Lscale_tail:
    cmpq %rsi, %rbp
    jle .Lscale_done
.Lscale_scalar:
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rdx
    incq %rsi
    cmpq %rsi, %rbp
    jg .Lscale_scalar

.Lscale_done:

    # Phase B: k loop
    xorq %r15, %r15          # k = 0
    movq %r9, %r11           # r11 = B pointer, we'll advance it each k

    # Save nj in r10 for use in vector loop (avoid clobbering rbp)
    movq %rbp, %r10

.Lk_loop:
    cmpq %rbx, %r15
    jge .Lnext_i

    # Load alpha * A[i*nk + k]
    movsd (%r14), %xmm3
    mulsd %xmm0, %xmm3       # alpha * A
    vbroadcastsd %xmm3, %ymm3

    # Inner j loop: C[i][j] += alpha * A * B[k][j]
    xorq %rsi, %rsi          # j = 0
    movq %r13, %rdx          # C_i pointer start

    # Vector loop
.Lupdate_vec:
    leaq 4(%rsi), %rax
    cmpq %rax, %r10
    jl .Lupdate_tail

    vmovupd (%r11), %ymm4    # B[k][j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4 # * alpha*A
    vmovupd (%rdx), %ymm5    # C[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx)

    addq $32, %rdx
    addq $32, %r11
    addq $4, %rsi
    jmp .Lupdate_vec

.Lupdate_tail:
    cmpq %rsi, %r10
    jle .Lupdate_done
.Lupdate_scalar:
    movsd (%r11), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%rdx), %xmm4
    movsd %xmm4, (%rdx)
    addq $8, %rdx
    addq $8, %r11
    incq %rsi
    cmpq %rsi, %r10
    jg .Lupdate_scalar

.Lupdate_done:
    # Advance B pointer by nj*8 for next k
    movq %rbp, %rax
    shlq $3, %rax
    addq %rax, %r11

    # Advance A pointer
    addq $8, %r14

    incq %r15                # k++
    jmp .Lk_loop

.Lnext_i:
    incq %r12                # i++
    jmp .Li_loop

.Ldone:
    vzeroupper               # clear upper halves of ymm registers (good practice)
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gemm, .-gemm
