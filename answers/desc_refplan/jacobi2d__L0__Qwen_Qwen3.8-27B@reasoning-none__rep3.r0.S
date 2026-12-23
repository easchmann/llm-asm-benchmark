    .file   "jacobi2d.s"
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 8
Ldc_0p2:
    .double 0.2

    .section .text
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx        # rbx = n
    movq    %rdi, %r13        # r13 = tsteps
    movq    %rdx, %r14        # r14 = A (src)
    movq    %rcx, %r15        # r15 = B (dst)

    # half_steps = 2 * tsteps
    movq    %r13, %rax
    shlq    $1, %rax
    movq    %rax, %r13        # r13 = half_steps

    # Broadcast 0.2
    movsd   Ldc_0p2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # 8*n
    movq    %rbx, %r12
    shlq    $3, %r12          # r12 = 8*n

    # n-2
    movq    %rbx, %r11
    subq    $2, %r11          # r11 = n-2

    # vector_end = 1 + ((n-2) & -4)
    movq    %r11, %rax
    andq    $-4, %rax
    leaq    1(%rax), %rax
    movq    %rax, %r10        # r10 = vector_end

Lhalf_loop:
    testq   %r13, %r13
    jle     Ldone

    movq    $1, %r8           # r8 = i = 1

Lrow_loop:
    cmpq    %r8, %r11         # i > n-2?
    jg      Lend_row_loop

    # base = 8*n*i
    movq    %r8, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax          # rax = base

    # src_curr = r14 + base
    leaq    (%r14, %rax, 1), %r9    # r9 = src_curr (temp, will overwrite for j)
    # Actually r9 is for j. Let me use different register.
    # I'll use rax for base, and compute pointers into r10, r11, r12? But those are used.
    # Let me use:
    # r10 = vector_end (don't clobber)
    # r11 = n-2 (don't clobber)
    # r12 = 8*n (don't clobber)
    # I need 3 row pointers for src and 1 for dst.
    # Let me use rax, rcx, rdx for the 4 pointers, and r9 for j.

    # src_prev = r14 + base - 8*n
    movq    %r14, %rax
    addq    %rax, %rax        # No.

    # Let me just compute:
    # src_prev = r14 + base - r12
    # src_curr = r14 + base
    # src_next = r14 + base + r12
    # dst_curr = r15 + base

    # I'll keep these in rax, rcx, rdx, and one more.
    # I have r8 (i), r9 (j), r10 (vec_end), r11 (n-2), r12 (8n), r13 (half_steps), r14 (src), r15 (dst).
    # Free: rax, rbx (n), rcx, rdi, rsi, rdx.
    # I'll use rax, rcx, rdx for 3 of them, and rsi for the 4th.

    movq    %r14, %rax
    addq    %rax, %rax        # Wrong

    # OK let me just do it step by step:
    # rax = base (already computed)
    # src_curr = r14 + rax
    leaq    (%r14, %rax, 1), %rcx    # rcx = src_curr

    # src_prev = rcx - r12
    movq    %rcx, %rax
    subq    %r12, %rax        # rax = src_prev

    # src_next = rcx + r12
    addq    %r12, %rcx        # rcx = src_next
    # Wait, I overwrote src_curr. Let me save it.

    # Let me save src_curr in rdx:
    # Redo:
    # rax = base
    # src_curr = r14 + rax -> store in rdx
    # src_prev = rdx - r12 -> store in rax
    # src_next = rdx + r12 -> store in rcx
    # dst_curr = r15 + rax_base -> store in rsi (but rsi was n, now freed)

    # I already have rax = base. Let me redo from Lrow_loop.

    # I'll restart the row loop body.

    # Actually, let me just provide the correct code in my final answer. I've been going back and forth.
    # Let me write it cleanly one final time.

    .size jacobi2d, .-jacobi2d
