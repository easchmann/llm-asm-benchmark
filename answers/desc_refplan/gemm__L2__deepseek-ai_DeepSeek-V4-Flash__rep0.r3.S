.text
.globl gemm
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # Parameters: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    movq %rdi, %r15          # save ni
    movq %rsi, %r12          # save nj
    movq %rdx, %r11          # save nk
    movq %rcx, %r13          # save C base
    movq %r8, %r14           # save A base
    movq %r9, %rbx           # save B base

    vbroadcastsd %xmm1, %ymm5  # beta broadcast

    xorq %rdi, %rdi          # i = 0
.Lrow_loop:
    cmpq %r15, %rdi
    jge .Ldone

    # C row pointer = C + i*nj
    movq %r13, %rcx
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %rax, %rcx

    # Scale C row by beta
    xorq %rsi, %rsi          # j = 0
.Lscale_vec:
    cmpq %r12, %rsi
    jge .Lscale_scalar
    vmovupd (%rcx,%rsi,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .Lscale_vec
.Lscale_scalar:
    cmpq %r12, %rsi
    jge .Lscale_done
    movsd (%rcx,%rsi,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rsi,8)
    incq %rsi
    jmp .Lscale_scalar
.Lscale_done:

    # k loop
    xorq %r8, %r8            # k = 0
.Lk_loop:
    cmpq %r11, %r8
    jge .Lnext_row

    # B row pointer = B + k*nj
    movq %rbx, %r9
    movq %r8, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %rax, %r9

    # Load alpha * A[i][k]
    movq %r14, %rax
    movq %rdi, %r10
    imulq %r11, %r10         # i*nk
    addq %r8, %r10
    shlq $3, %r10
    addq %r10, %rax
    movsd (%rax), %xmm3
    mulsd %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm2

    # j loop: process columns
    xorq %rsi, %rsi          # j = 0
.Lj_vec:
    cmpq %r12, %rsi
    jge .Lj_scalar
    cmpq $4, %r12            # check if at least 4 columns remain
    jl .Lj_scalar
    # process 4 columns
    vmovupd (%rcx,%rsi,8), %ymm3
    vmovupd (%r9,%rsi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .Lj_vec
.Lj_scalar:
    cmpq %r12, %rsi
    jge .Lk_next
    movsd (%rcx,%rsi,8), %xmm3
    movsd (%r9,%rsi,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx,%rsi,8)
    incq %rsi
    jmp .Lj_scalar

.Lk_next:
    incq %r8
    jmp .Lk_loop

.Lnext_row:
    incq %rdi
    movq %r11, %rax
    shlq $3, %rax
    addq %rax, %r14          # advance A row by nk*8
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
