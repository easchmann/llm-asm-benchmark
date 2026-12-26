        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        # ---- prologue: save callee-saved regs, keep rsp 16-byte aligned ----
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                # alignment + slot for alpha

        # ---- System V: m=%rdi, n=%rsi, alpha=%xmm0, A=%rdx, B=%rcx ----
        movq    %rdx, %r12              # A0 = base of A
        movq    %rcx, %r13              # B0 = base of B
        movq    %rsi, %r14              # n
        movq    %rdi, %r15              # rows left to process (starts at m)

        movq    %rsi, %rbx
        shlq    $3, %rbx                # Sb = n*8  (byte stride of a B row)
        movq    %rdi, %rbp
        shlq    $3, %rbp                # Sa = m*8  (byte stride of an A column)

        vmovsd  %xmm0, (%rsp)           # keep alpha for broadcast
        vbroadcastsd (%rsp), %ymm15     # alpha x 4 lanes  (AVX, memory form)
        vmovddup (%rsp), %xmm14         # alpha x 2 lanes
        # %xmm0 keeps the scalar alpha for the 1-wide tail

        movq    %r13, %rdi              # pB = &B[i][0],   i = 0 at entry
        movq    %r12, %rsi              # pA = &A[i][i],   i = 0 at entry

.Louter:
        # ---- setup for row i ----
        movq    %r15, %r10
        decq    %r10                    # kcount = m-i-1 (may be 0)

        movq    %r14, %rdx
        andq    $-4, %rdx               # n & ~3
        leaq    (%rdi,%rdx,8), %rdx     # vend = pB + 8*(n & ~3)

        movq    %rdi, %rax              # pV = running column pointer in row i

        # ============ main vector loop: 4 doubles (ymm) per pass =============
.Lvec:
        cmpq    %rdx, %rax
        je      .Lvecdone

        vmovupd (%rax), %ymm6           # acc = B[i][j..j+3]   (seed row)

        leaq    (%rsi,%rbp), %r9        # pAk = &A[i+1][i]      (column i)
        leaq    (%rax,%rbx), %r8        # pBk = &B[i+1][j..j+3] (FIX: same columns j)
        movq    %r10, %r11
        testq   %r11, %r11
        jz      .Lveckdone
.Lveck:
        vbroadcastsd (%r9), %ymm8       # A[k][i] x 4
        vmovupd (%r8), %ymm9            # B[k][j..j+3]
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6
        addq    %rbp, %r9               # next element down column i of A
        addq    %rbx, %r8               # next row of B
        decq    %r11
        jnz     .Lveck
.Lveckdone:
        vmulpd  %ymm15, %ymm6, %ymm6    # scale by alpha
        vmovupd %ymm6, (%rax)           # store after the whole k loop
        addq    $32, %rax               # 4 doubles
        jmp     .Lvec
.Lvecdone:

        # ====== tail: at most one 2-wide (xmm) and one 1-wide (scalar) ======
        movq    %r14, %r11
        andq    $2, %r11                # (n & 3) >= 2 ?
        jz      .Ltail1

        # ---- 2-wide pass at column (n & ~3) ----
        vmovupd (%rax), %xmm6           # acc = B[i][j..j+1]

        leaq    (%rsi,%rbp), %r9        # &A[i+1][i]
        leaq    (%rax,%rbx), %r8        # &B[i+1][j..j+1]  (FIX)
        movq    %r10, %r11
        testq   %r11, %r11
        jz      .Lp2done
.Lp2k:
        vmovddup (%r9), %xmm8           # A[k][i] x 2
        vmovupd (%r8), %xmm9            # B[k][j..j+1]
        vmulpd  %xmm8, %xmm9, %xmm9
        vaddpd  %xmm9, %xmm6, %xmm6
        addq    %rbp, %r9
        addq    %rbx, %r8
        decq    %r11
        jnz     .Lp2k
.Lp2done:
        vmulpd  %xmm14, %xmm6, %xmm6
        vmovupd %xmm6, (%rax)
        addq    $16, %rax               # 2 doubles

.Ltail1:
        testb   $1, %r14b               # n odd ?
        jz      .Lrowdone

        # ---- 1-wide pass at column n-1 (already at %rax) ----
        vmovsd  (%rax), %xmm6           # acc = B[i][n-1]

        leaq    (%rsi,%rbp), %r9        # &A[i+1][i]
        leaq    (%rax,%rbx), %r8        # &B[i+1][n-1]     (FIX)
        movq    %r10, %r11
        testq   %r11, %r11
        jz      .Lp1done
.Lp1k:
        vmovsd  (%r9), %xmm8            # A[k][i]
        vmovsd  (%r8), %xmm9            # B[k][n-1]
        vmulsd  %xmm8, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm6, %xmm6
        addq    %rbp, %r9
        addq    %rbx, %r8
        decq    %r11
        jnz     .Lp1k
.Lp1done:
        vmulsd  %xmm0, %xmm6, %xmm6
        vmovsd  %xmm6, (%rax)

.Lrowdone:
        # ---- advance to row i+1 ----
        addq    %rbx, %rdi              # pB += Sb
        leaq    8(%rsi,%rbp), %rsi      # pA -> &A[i+1][i+1] (= &A[i][i] + Sa + 8)
        decq    %r15
        jnz     .Louter

        # ---- epilogue ----
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
