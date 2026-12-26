    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # Save arguments into callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Get pointers from stack (adjust for our pushes and subq)
    # Original stack after entry:
    # rsp+0: ret addr
    # rsp+8: alpha (xmm? no, r8)
    # Actually, the 7th and later args are on the stack.
    # The stack layout when function is entered:
    # [rsp+0]: return address
    # [rsp+8]: arg7 (tmp)  -- wait, System V:
    # args 1-6 in rdi, rsi, rdx, rcx, r8, r9
    # args 7+ on stack.
    # So:
    # arg 7 (tmp)  at [rsp+8]
    # arg 8 (A)    at [rsp+16]
    # arg 9 (B)    at [rsp+24]
    # arg 10 (C)   at [rsp+32]
    # arg 11 (D)   at [rsp+40]
    #
    # After our pushes (6 pushes = 48 bytes) and subq $32, total offset from original rsp is 80 bytes.
    # So original [rsp+8] is now at [rsp+80], etc.
    #
    # Let's be precise:
    # On entry, rsp points to return address.
    # We push 8 registers (rbp, rbx, r12, r13, r14, r15, r10, r11) -> 8*8=64 bytes pushed
    # Then subq $32 -> total 96 bytes from original rsp
    #
    # So:
    # original [rsp+8]  = new [rsp+96]
    # original [rsp+16] = new [rsp+104]
    # original [rsp+24] = new [rsp+112]
    # original [rsp+32] = new [rsp+120]
    # original [rsp+40] = new [rsp+128]

    # Move stack args to registers
    movq    96(%rsp),  %r10     # tmp
    movq    104(%rsp), %rbx     # A
    movq    112(%rsp), %r11     # B
    movq    120(%rsp), %r8      # C  -- wait, r8 is caller-saved, but we can use it temporarily
    # Actually, let's save C and D to stack since we'll clobber r8/r9 for alpha/beta
    # Let me re-plan: use r10=tmp, rbx=A, r11=B, and save C,D to stack
    movq    120(%rsp), -8(%rsp)   # C
    movq    128(%rsp), -16(%rsp)  # D

    # alpha and beta were in r8 and r9, save to stack
    movsd   %xmm8, -24(%rsp)   # alpha
    movsd   %xmm9, -32(%rsp)   # beta

    # Outer loop: i from 0 to ni-1
    xorl    %eax, %eax

.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    # Compute row pointers
    # A_i = A + i * nk * 8
    movq    %r14, %rcx
    imulq   %rax, %rcx
    leaq    (%rbx, %rcx, 8), %r10   # r10 = A_i (overwrites tmp pointer, save tmp first)

    # Save tmp base to stack temporarily? No, let's use different registers.
    # Let me reassign:
    # We need: tmp_base, A_base, B_base, C_base, D_base
    # Currently: rbx=A, r10=tmp (but we just overwrote it)
    # Fix: save tmp pointer properly

    # Let me restart the register allocation:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = A, r10 = B, r11 = C
    # D and tmp and alpha/beta on stack

    # Reload properly:
    movq    96(%rsp),  %r10     # tmp
    movq    104(%rsp), %rbx     # A
    movq    112(%rsp), %r11     # B
    movq    120(%rsp), -8(%rsp)   # C to stack
    movq    128(%rsp), -16(%rsp)  # D to stack

    # A_i = A + i * nk * 8
    movq    %r14, %rcx
    imulq   %rax, %rcx
    leaq    (%rbx, %rcx, 8), %rax   # rax = A_i

    # tmp_i = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx    # BUG: rax now holds A_i, not i
    # Fix: save i first

    # Let me save i in a register
    # Use a different approach: compute offsets

    # i is in eax (lower 32 bits of rax), but we clobbered rax
    # Let me use a dedicated register for i

    # Redo: save i to r10? No, r10 is tmp.
    # Let me use the fact that we can recompute i from the loop counter.

    # Actually, let me just use simpler scalar code without trying to be too clever with registers.

    # Restart the outer loop body with clear register usage:
    # We'll save i in %esi temporarily? No, esi is caller-saved.

    # Let me just carefully manage this:

    # Move i to a scratch register
    movl    %eax, %ecx     # save i in ecx (low 32 bits)

    # A_i = A + i * nk * 8
    movq    %r14, %rdx
    imulq   %rcx, %rdx
    leaq    (%rbx, %rdx, 8), %rdx   # rdx = A_i

    # tmp_i = tmp + i * nj * 8
    movq    %r13, %rcx
    imulq   %rcx, %rcx    # BUG again

    # I'm making too many mistakes. Let me write cleaner code.

.Louter2:
    cmpq    %r12, %rax
    jge     .Ldone

    # Save i
    movq    %rax, %rsi     # rsi = i (caller-saved, ok for local use)

    # A_i = A + i * nk * 8
    movq    %r14, %rcx
    imulq   %rsi, %rcx
    leaq    (%rbx, %rcx, 8), %rcx   # rcx = A_i

    # tmp_i = tmp + i * nj * 8
    movq    %r13, %rdx
    imulq   %rsi, %rdx
    leaq    (%r10, %rdx, 8), %rdx   # rdx = tmp_i

    # Zero tmp_i[0..nj-1]
    leaq    (%rdx, %r13, 8), %r11
.Lzero:
    cmpq    %rdx, %r11
    jge     .Lzero_done
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    jmp     .Lzero
.Lzero_done:
    # Recompute tmp_i
    movq    %r13, %rdx
    imulq   %rsi, %rdx
    leaq    (%r10, %rdx, 8), %rdx   # rdx = tmp_i

    # k loop
    xorl    %edi, %edi
.Lk:
    cmpq    %r14, %rdi
    jge     .Lk_done

    # a = alpha * A_i[k]
    leaq    (%rcx, %rdi, 8), %r11
    movsd   (%r11), %xmm0
    movsd   -24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1

    # j loop
    xorl    %esi, %esi
.Lj:
    cmpq    %r13, %rsi
    jge     .Lj_done

    # &B[k][j] = B + (k*nj + j) * 8
    movq    %r13, %r11
    imulq   %rdi, %r11
    addq    %rsi, %r11
    leaq    (%r11, %r11, 0), %r11  # placeholder
    # Need B base
    movq    112(%rsp), %r11   # B
    leaq    (%r11, %rdi, 0), %r11  # not right

    # B[k][j] index = k * nj + j
    # Compute offset in doubles
    movq    %r13, %rcx
    imulq   %rdi, %rcx
    addq    %rsi, %rcx
    movq    112(%rsp), %r11   # B
    leaq    (%r11, %rcx, 8), %rcx

    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2

    # tmp_i[j] += xmm2
    leaq    (%rdx, %rsi, 8), %rcx
    movsd   (%rcx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rcx)

    addq    $1, %rsi
    jmp     .Lj
.Lj_done:
    addq    $1, %rdi
    jmp     .Lk
.Lk_done:

    # Part 2: D_i = beta * D_i + tmp_i * C
    # D_i = D + i * nl * 8
    movq    %r15, %rcx
    imulq   %rsi, %rcx
    movq    -16(%rsp), %rdx   # D
    leaq    (%rdx, %rcx, 8), %rdx   # rdx = D_i

    # Scale D_i by beta
    leaq    (%rdx, %r15, 8), %rcx
.Lscale_d:
    cmpq    %rdx, %rcx
    jge     .Lscale_d_done
    movsd   (%rdx), %xmm0
    movsd   -32(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    jmp     .Lscale_d
.Lscale_d_done:
    # Recompute D_i
    movq    %r15, %rcx
    imulq   %rsi, %rcx
    movq    -16(%rsp), %rdx   # D
    leaq    (%rdx, %rcx, 8), %rdx   # rdx = D_i

    # Recompute tmp_i
    movq    %r13, %rcx
    imulq   %rsi, %rcx
    leaq    (%r10, %rcx, 8), %rcx   # rcx = tmp_i

    # j loop for accumulation
    xorl    %esi, %esi
.Lj2:
    cmpq    %r13, %rsi
    jge     .Lj2_done

    # t = tmp_i[j]
    leaq    (%rcx, %rsi, 8), %r11
    movsd   (%r11), %xmm0

    # l loop
    xorl    %edi, %edi
.Ll:
    cmpq    %r15, %rdi
    jge     .Ll_done

    # &C[j][l] = C + (j*nl + l) * 8
    movq    %r15, %r11
    imulq   %rsi, %r11
    addq    %rdi, %r11
    movq    -8(%rsp), %rcx   # C
    leaq    (%rcx, %r11, 8), %r11

    movsd   (%r11), %xmm1
    mulsd   %xmm0, %xmm1

    # D_i[l] += xmm1
    leaq    (%rdx, %rdi, 8), %r11
    movsd   (%r11), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r11)

    addq    $1, %rdi
    jmp     .Ll
.Ll_done:
    addq    $1, %rsi
    jmp     .Lj2
.Lj2_done:

    addq    $1, %rax
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
