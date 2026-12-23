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
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Load pointers from stack
    # After 6 pushes (48 bytes) + subq 16 = 64 bytes offset from original rsp
    # But wait, on entry rsp points to return address.
    # Push rbp (rsp-8), push rbx (rsp-16), push r12 (rsp-24), push r13 (rsp-32), push r14 (rsp-40), push r15 (rsp-48)
    # subq 16 (rsp-64)
    # So original [rsp+8] is now [rsp+64+8] = [rsp+72]?
    # Let's trace carefully:
    # Entry: rsp -> [ret_addr]
    # push rbp: rsp -> [rbp_saved], [ret_addr] is at rsp+8
    # push rbx: rsp -> [rbx_saved], [rbp_saved] at rsp+8, [ret] at rsp+16
    # push r12: rsp+24 is ret
    # push r13: rsp+32 is ret
    # push r14: rsp+40 is ret
    # push r15: rsp+48 is ret
    # subq 16: rsp+64 is ret
    # Original args on stack:
    # arg7 (tmp) was at [rsp_entry + 8]
    # arg8 (A)   was at [rsp_entry + 16]
    # arg9 (B)   was at [rsp_entry + 24]
    # arg10 (C)  was at [rsp_entry + 32]
    # arg11 (D)  was at [rsp_entry + 40]
    # Since rsp now = rsp_entry - 64,
    # [rsp_entry + 8] = [rsp + 72]
    # [rsp_entry + 16] = [rsp + 80]
    # [rsp_entry + 24] = [rsp + 88]
    # [rsp_entry + 32] = [rsp + 96]
    # [rsp_entry + 40] = [rsp + 104]

    movq    72(%rsp),  %r10     # tmp
    movq    80(%rsp),  %r11     # A
    movq    88(%rsp),  %rbx     # B
    movq    96(%rsp),  %r8      # C
    movq    104(%rsp), %r9      # D -- wait, r9 holds beta. Let's use different regs.

    # Let's save C and D to stack to preserve r8 (alpha) and r9 (beta)
    movq    %r8, -8(%rsp)       # Save C pointer
    movq    %r9, -16(%rsp)      # Save D pointer

    # alpha is in xmm8, beta in xmm9 (passed in registers for double in System V)
    # Actually, System V for doubles: alpha in xmm8, beta in xmm9?
    # No, for x86-64 System V:
    # Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9, then stack.
    # Float args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7, then stack.
    # The function signature: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # Args:
    # 1. ni (long) -> RDI
    # 2. nj (long) -> RSI
    # 3. nk (long) -> RDX
    # 4. nl (long) -> RCX
    # 5. alpha (double) -> XMM0
    # 6. beta (double) -> XMM1
    # 7. tmp (ptr) -> R8
    # 8. A (ptr) -> R9
    # 9. B (ptr) -> Stack +8
    # 10. C (ptr) -> Stack +16
    # 11. D (ptr) -> Stack +24

    # I made a mistake in the argument mapping above. Let's fix it.
    # R8 = tmp, R9 = A
    # Stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    # Redo register loading:
    movq    72(%rsp),  %rbx     # B  (since original [rsp+8] -> [rsp+72])
    movq    80(%rsp),  %r8      # C  (since original [rsp+16] -> [rsp+80])
    movq    88(%rsp),  %r9      # D  (since original [rsp+24] -> [rsp+88])

    # Save C and D to stack since we need to keep them
    movq    %r8, -8(%rsp)
    movq    %r9, -16(%rsp)

    # alpha in XMM0, beta in XMM1. Save to stack or keep in XMM registers?
    # We can keep them in XMM0 and XMM1 if we don't clobber them, or save to stack.
    # Let's save to stack for safety.
    movsd   %xmm0, -24(%rsp)    # alpha
    movsd   %xmm1, -32(%rsp)    # beta

    # Now:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # r10 = tmp, r11 = A, rbx = B
    # C at -8(%rsp), D at -16(%rsp)
    # alpha at -24(%rsp), beta at -32(%rsp)

    xorl    %eax, %eax          # i = 0

.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    movq    %rax, %rsi          # rsi = i

    # A_i = A + i * nk * 8
    movq    %r14, %rcx
    imulq   %rsi, %rcx
    leaq    (%r11, %rcx, 8), %rcx   # rcx = A_i

    # tmp_i = tmp + i * nj * 8
    movq    %r13, %rdx
    imulq   %rsi, %rdx
    leaq    (%r10, %rdx, 8), %rdx   # rdx = tmp_i

    # Zero tmp_i[0..nj-1]
    leaq    (%rdx, %r13, 8), %r11
.Lzero:
    cmpq    %r11, %rdx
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
    # xmm1 = alpha * A[i,k]

    # j loop
    xorl    %esi, %esi
.Lj:
    cmpq    %r13, %rsi
    jge     .Lj_done

    # B[k][j] = B + (k * nj + j) * 8
    movq    %r13, %r11
    imulq   %rdi, %r11
    addq    %rsi, %r11
    leaq    (%rbx, %r11, 8), %r11   # r11 = &B[k][j]

    movsd   (%r11), %xmm2
    mulsd   %xmm1, %xmm2
    # xmm2 = alpha * A[i,k] * B[k,j]

    # tmp_i[j] += xmm2
    leaq    (%rdx, %rsi, 8), %r11
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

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
    movq    -16(%rsp), %rdx
    leaq    (%rdx, %rcx, 8), %rdx   # rdx = D_i

    # Scale D_i by beta
    leaq    (%rdx, %r15, 8), %rcx
.Lscale_d:
    cmpq    %rcx, %rdx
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
    movq    -16(%rsp), %rdx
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

    # C[j][l] = C + (j * nl + l) * 8
    movq    %r15, %r11
    imulq   %rsi, %r11
    addq    %rdi, %r11
    movq    -8(%rsp), %rcx
    leaq    (%rcx, %r11, 8), %r11   # r11 = &C[j][l]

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
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
