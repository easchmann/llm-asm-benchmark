.text
.globl trmv

trmv:
    # Inputs: rdi=n, rsi=L, rdx=x, rcx=y
    # We need n throughout for row stride. Save n in r12 (callee-saved? No, we should save/restore if we use it, or use a caller-saved reg).
    # Actually, per SysV, r12-r15 are callee-saved, so we must save/restore them if we use them.
    # Let's use caller-saved regs: r8-r11 are caller-saved in SysV AMD64.
    # r12 would require push/pop. Let's just use r8-r11.

    # Plan:
    # r8 = i (row index)
    # r9 = j (column index in inner loops)
    # r10 = i + 1
    # r11 = (i+1) & ~3
    # We need n for computing row stride: 8*n bytes per row.
    # We can recompute or keep n in a reg. rdi still has n, but we use rdi? No, rdi is just the initial value.
    # Actually after the function starts, rdi is free to use? No, rdi is caller-saved and we can use it, but we need n.
    # Let's save n in r12 with push/pop, or just reload from a saved location.
    # Simplest: use r12 for n, with push/pop.

    pushq   %r12
    movq    %rdi, %r12       # r12 = n
    testq   %r12, %r12
    je      .Lend

    xorl    %r8d, %r8d       # i = 0

.Lrow_loop:
    # r8 = i, rsi = &L[i*n], rdx = x, rcx = y, r12 = n
    leaq    1(%r8), %r10     # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11        # r11 = (i+1) & ~3

    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %r9d, %r9d       # j = 0

    cmpq    %r11, %r9
    jge     .Lvec_done

.Lvec_loop:
    vmovupd 0(%rsi, %r9, 8), %ymm1
    vmulupd 0(%rdx, %r9, 8), %ymm1, %ymm1
    vaddupd %ymm0, %ymm1, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvec_loop

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm0, %xmm1, %xmm0
    vextractf64 $1, %xmm0, %xmm1
    vaddsd    %xmm0, %xmm1, %xmm0

    cmpq    %r10, %r9
    jge     .Lstore

.Lscalar_loop:
    vmovsd  0(%rsi, %r9, 8), %xmm1
    vmulsd  0(%rdx, %r9, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, 0(%rcx, %r8, 8)

    # Advance rsi by 8*n
    leaq    (%rsi, %r12, 8), %rsi

    incq    %r8
    cmpq    %r12, %r8
    jl      .Lrow_loop

.Lend:
    vzeroupper
    popq    %r12
    ret
