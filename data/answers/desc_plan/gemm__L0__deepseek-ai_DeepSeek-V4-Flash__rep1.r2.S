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
    movq %rdi, %rsi          # rsi = ni (keep for loop comparison)

    # i = 0
    xorq %r12, %r12          # r12 = i

.Li_loop:
    cmpq %rsi, %r12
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
    xorq %r15, %r15          # j = 0
    movq %r13, %rdx          # C_i pointer

    vbroadcastsd %xmm1, %ymm2   # beta broadcast

    # Vector loop: j+4 <= nj
.Lscale_vec:
    leaq 4(%r15), %r10
    cmpq %r10, %rbp
    jl .Lscale_tail          # fewer than 4 left

    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)

    addq $32, %rdx
    addq $4, %r15
    jmp .Lscale_vec

.Lscale_tail:
    cmpq %r15, %rbp
    jle .Lscale_done
.Lscale_scalar:
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rdx
    incq %r15
    cmpq %r15, %rbp
    jg .Lscale_scalar

.Lscale_done:

    # Phase B: k loop
    xorq %r11, %r11          # k = 0

    # Save nj in r10 for use in inner loops
    movq %rbp, %r10

.Lk_loop:
    cmpq %rbx, %r11
    jge .Lnext_i

    # Load alpha * A[i*nk + k]
    movsd (%r14), %xmm3
    mulsd %xmm0, %xmm3       # alpha * A
    vbroadcastsd %xmm3, %ymm3

    # Compute B pointer for this k: B + k*nj*8
    movq %r11, %rax
    imulq %r10, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %r13    # r13 = B + k*nj*8

    # Inner j loop: C[i][j] += alpha * A * B[k][j]
    xorq %r15, %r15          # j = 0
    movq %r13, %rdx          # C_i pointer start (save original C row pointer)
    # r13 is now B pointer, need to save C row pointer elsewhere
    movq %r13, %r14          # save C row pointer in r14 (but we need A pointer too)
    # Actually, let's use a different register for C row pointer
    movq %r13, %r14          # r14 = B pointer for this k
    # We need C row pointer - use another register
    # Let's use r13 for C row pointer and r14 for B pointer
    movq %r13, %r14          # r14 = B pointer for this k
    # Need to re-save C row pointer
    # Original C row pointer was in r13 before we overwrote it, so save it
    # Actually we need to be more careful - let's just compute fresh
    leaq (%rcx,%rax), %r13   # recompute C row pointer for i
    # But rax was just used for B offset, so we need a different approach
    # Let me restructure: save C row pointer before B computation
    movq %r13, %r14          # save C row pointer (but r13 was C row pointer)
    # Now compute B pointer into r13
    movq %r11, %rax
    imulq %r10, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %r13    # r13 = B + k*nj*8
    # r14 = C row pointer, r13 = B pointer

    # Vector loop
.Lupdate_vec:
    leaq 4(%r15), %rax
    cmpq %rax, %r10
    jl .Lupdate_tail

    vmovupd (%r13), %ymm4    # B[k][j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4 # * alpha*A
    vmovupd (%r14), %ymm5    # C[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14)

    addq $32, %r14
    addq $32, %r13
    addq $4, %r15
    jmp .Lupdate_vec

.Lupdate_tail:
    cmpq %r15, %r10
    jle .Lupdate_done
.Lupdate_scalar:
    movsd (%r13), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%r14), %xmm4
    movsd %xmm4, (%r14)
    addq $8, %r14
    addq $8, %r13
    incq %r15
    cmpq %r15, %r10
    jg .Lupdate_scalar

.Lupdate_done:
    # Advance A pointer for next k
    addq $8, %r14

    incq %r11                # k++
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
