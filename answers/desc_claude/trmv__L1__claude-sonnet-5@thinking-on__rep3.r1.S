.globl trmv
.text
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8, %r8          # r8 = i (row index)
    mov     %rsi, %r9         # r9 = pointer to start of row i in L

.Louter_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    lea     1(%r8), %r10      # r10 = len = i+1 (number of valid columns)
    xor     %rax, %rax        # rax = j (column index)
    vxorpd  %ymm0, %ymm0, %ymm0

.Linner_vec:
    lea     4(%rax), %r11
    cmp     %r10, %r11
    jg      .Linner_tail
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $4, %rax
    jmp     .Linner_vec

.Linner_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Linner_scalar:
    cmp     %r10, %rax
    jge     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Linner_scalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    lea     (%r9,%rdi,8), %r9  # advance row pointer by n doubles
    inc     %r8
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    ret
