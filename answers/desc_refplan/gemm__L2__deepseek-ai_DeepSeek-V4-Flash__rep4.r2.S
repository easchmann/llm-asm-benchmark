.globl gemm
.type gemm, @function
.text
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # Parameters: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    movq %rdi, %r12            # r12 = ni
    movq %rsi, %r13            # r13 = nj
    movq %rdx, %r14            # r14 = nk
    movq %r9, %r10             # r10 = B base
    movq %r8, %r9              # r9 = A base
    movq %rcx, %r15            # r15 = C base

    # rbx = nj & ~3 (number of columns for vector part)
    movq %r13, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Row loop: i = 0 to ni-1
    xorq %rdi, %rdi            # i = 0

.Lrow:
    cmpq %r12, %rdi
    jge .Lend

    # C row pointer = C + i*nj*8
    movq %rdi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax            # rax = current C row

    # A row pointer = A + i*nk*8
    movq %rdi, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx
    addq %r9, %rcx             # rcx = current A row

    # Scale C row by beta
    movq %rax, %rdx            # rdx = C row pointer
    xorq %rsi, %rsi            # j = 0

    # Vector part of beta scaling
    cmpq $4, %rbx
    jl .Lscale_tail

.Lscale_vec:
    vmovupd (%rdx,%rsi,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rsi,8)
    addq $4, %rsi
    cmpq %rbx, %rsi
    jl .Lscale_vec

.Lscale_tail:
    cmpq %r13, %rsi
    jge .Lscale_done
.Lscale_tail_loop:
    movsd (%rdx,%rsi,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .Lscale_tail_loop

.Lscale_done:
    # k loop
    xorq %r11, %r11            # k = 0
    movq %r10, %r8             # r8 = B row pointer (starts at B base)

.Lk_loop:
    cmpq %r14, %r11
    jge .Lk_done

    # s = alpha * A[i][k]
    movsd (%rcx,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # j loop
    xorq %rsi, %rsi            # j = 0

    # Vector part of k loop
    cmpq $4, %rbx
    jl .Lk_tail

.Lk_vec:
    vmovupd (%rdx,%rsi,8), %ymm3
    vmovupd (%r8,%rsi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rsi,8)
    addq $4, %rsi
    cmpq %rbx, %rsi
    jl .Lk_vec

.Lk_tail:
    cmpq %r13, %rsi
    jge .Lk_j_done
.Lk_tail_loop:
    movsd (%rdx,%rsi,8), %xmm3
    movsd (%r8,%rsi,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdx,%rsi,8)
    incq %rsi
    cmpq %r13, %rsi
    jl .Lk_tail_loop

.Lk_j_done:
    # Advance B row pointer by nj*8
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r8

    # k++
    incq %r11
    jmp .Lk_loop

.Lk_done:
    # Advance to next row
    incq %rdi
    jmp .Lrow

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm
