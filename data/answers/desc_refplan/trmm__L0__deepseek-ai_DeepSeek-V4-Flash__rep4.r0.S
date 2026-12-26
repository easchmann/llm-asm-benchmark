    .text
    .globl trmm
trmm:
    pushq %rbx
    pushq %r12

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    movq %rsi, %r12
    andq $-4, %r12          # r12 = n rounded down to multiple of 4

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha in all lanes

    xorl %r9d, %r9d         # i = 0

.Lrow_loop:
    cmpq %rdi, %r9          # if (i >= m) done
    jge .Ldone

    leaq (,%r9,8), %rax
    imulq %rsi, %rax        # 8 * n * i
    addq %rcx, %rax         # r8 = &B[i][0]
    movq %rax, %r8

    # k = i+1
    leaq 1(%r9), %r11
    cmpq %rdi, %r11
    jge .Lscale            # if k >= m, skip inner loop

.Lk_loop:
    # compute address A[k*m + i]
    movq %rdi, %rax        # m
    imulq %r11, %rax       # k*m
    addq %r9, %rax         # + i
    leaq (%rdx,%rax,8), %rax   # A + 8*(k*m+i)

    vbroadcastsd (%rax), %ymm2  # ymm2 = A[k][i]

    # compute address B[k][0]
    leaq (,%r11,8), %rax
    imulq %rsi, %rax       # 8 * n * k
    addq %rcx, %rax        # r10 = &B[k][0]
    movq %rax, %r10

    # vector part: j = 0 .. r12 step 4
    xorl %ebx, %ebx        # j = 0
    cmpq %r12, %rbx
    jge .Lscalar_tail

.Lvec_loop:
    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvec_loop

.Lscalar_tail:
    # scalar tail: j = r12 .. n-1
    movq %r12, %rbx
    cmpq %rsi, %rbx
    jge .Lnext_k

.Lscalar_loop:
    movsd (%r8,%rbx,8), %xmm3
    movsd (%r10,%rbx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscalar_loop

.Lnext_k:
    incq %r11
    cmpq %rdi, %r11
    jl .Lk_loop

.Lscale:
    # scale row i by alpha
    xorl %ebx, %ebx
    cmpq %r12, %rbx
    jge .Lscale_scalar

.Lscale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vec

.Lscale_scalar:
    movq %r12, %rbx
    cmpq %rsi, %rbx
    jge .Lnext_row

.Lscale_scalar_loop:
    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscale_scalar_loop

.Lnext_row:
    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
