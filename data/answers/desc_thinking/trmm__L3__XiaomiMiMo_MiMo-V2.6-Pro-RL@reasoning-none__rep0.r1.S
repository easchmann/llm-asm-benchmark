.globl trmm
.text

trmm:
    # rdi = m (rows of A, rows of B)
    # rsi = n (cols of B)
    # xmm0 = alpha
    # rdx = A (m x m, row-major)
    # rcx = B (m x n, row-major)

    cmpq $1, %rdi
    jl .Ldone

    # Broadcast alpha
    vbroadcastsd %xmm0, %ymm15

    # Outer loop: for i = m-1 downto 0
    leaq -1(%rdi), %r9

.Lloop_i:
    # ptr_i = B + i*n*8
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r8   # r8 = &B[i][0]

    # ---- Step 1: scale row i by alpha ----
    movq %rsi, %r10
    movq %r8, %rax

.Lscale8:
    cmpq $8, %r10
    jb .Lscale4
    vmovupd (%rax), %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq $64, %rax
    subq $8, %r10
    jmp .Lscale8

.Lscale4:
    cmpq $4, %r10
    jb .Lscale1
    vmovupd (%rax), %xmm1
    vmulpd %xmm15, %xmm1, %xmm1
    vmovupd %xmm1, (%rax)
    addq $32, %rax
    subq $4, %r10
    jmp .Lscale1

.Lscale1:
    test %r10, %r10
    jz .Lscale_done
    vmovsd (%rax), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)
    addq $8, %rax
    dec %r10
    jnz .Lscale1

.Lscale_done:

    # ---- Step 2: for k = i+1 .. m-1: B[i][*] += A[k][i] * B[k][*] ----
    leaq 1(%r9), %r11   # r11 = i+1

.Lloop_k:
    cmpq %rdi, %r11
    jge .Lnext_i
    movq %r11, %r12
    cmp %r11, %r11       # placeholder removed below
    # A[k][i] at rdx + k*m*8 + i*8
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%rdx,%rax,8), %r12
    vmovsd (%r12), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # r10 = &B[k][0]
    movq %r11, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r10

    movq %r8, %rax       # rax = &B[i][0]
    movq %rsi, %r12      # r12 = n (counter)

.Ladd8:
    cmpq $8, %r12
    jb .Ladd4
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq $64, %r10
    addq $64, %rax
    subq $8, %r12
    jmp .Ladd8

.Ladd4:
    cmpq $4, %r12
    jb .Ladd1
    vmovupd (%r10), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd (%rax), %xmm2, %xmm2
    vmovupd %xmm2, (%rax)
    addq $32, %r10
    addq $32, %rax
    subq $4, %r12
    jmp .Ladd1

.Ladd1:
    test %r12, %r12
    jz .Ladd_done
    vmovsd (%r10), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rax), %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    addq $8, %r10
    addq $8, %rax
    dec %r12
    jnz .Ladd1

.Ladd_done:
    inc %r11
    jmp .Lloop_k

.Lnext_i:
    dec %r9
    test %r9, %r9
    jns .Lloop_i

.Ldone:
    vzeroupper
    ret
