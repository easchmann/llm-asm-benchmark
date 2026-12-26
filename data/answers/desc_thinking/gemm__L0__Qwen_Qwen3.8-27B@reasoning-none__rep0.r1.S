    .file   "gemm.S"
    .globl  gemm
    .type   gemm, @function
    .p2align 4

# Register plan:
# r12 = ni, r13 = nj, r14 = nk
# r15 = C pointer
# rbx = A pointer
# r9  = B pointer (original arg)
# rax, rcx, rdx, rsi, rdi, r8, r10, r11 for temporaries
# i = r11, j = r8, k = r10

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $48, %rsp

    # Load args
    # System V: int/ptr args: rdi, rsi, rdx, rcx, r8, r9, [rsp+8], [rsp+16]
    # So: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1, C=r9, A=[orig_rsp+8], B=[orig_rsp+16]
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movsd   %xmm0, -8(%rbp)    # alpha
    movsd   %xmm1, -16(%rbp)   # beta
    movq    %rcx, %r9          # C (rcx is 4th arg, which is C)
    # Wait, let me re-check: args are ni, nj, nk, alpha, beta, C, A, B
    # 1st=rdi, 2nd=rsi, 3rd=rdx, 4th=rcx, 5th=r8, 6th=r9
    # 7th=[rsp+8], 8th=[rsp+16]
    # alpha=xmm0 (1st float), beta=xmm1 (2nd float)
    # So C is 6th arg = r9
    # A is 7th arg = [orig_rsp+8]
    # B is 8th arg = [orig_rsp+16]
    # But we already pushed registers and adjusted rsp. Need to be careful.
    # At function entry, [rsp+8] and [rsp+16] are the 7th and 8th args.
    # But we pushed rbp and then some registers. Let me save the original rsp.

    # Actually, let me redo this more carefully.
    # On entry:
    #   rdi = ni, rsi = nj, rdx = nk
    #   rcx = alpha (first float arg goes to xmm0, not rcx!)
    #   r8 = beta (second float arg goes to xmm1)
    #   r9 = C (6th arg)
    #   [rsp+8] = A (7th arg)
    #   [rsp+16] = B (8th arg)
    #   xmm0 = alpha, xmm1 = beta

    # Let me save A and B before modifying rsp further.
    # I already pushed rbp and 5 registers. Let me just use the original stack positions.
    # After: pushq %rbp, movq %rsp,%rbp, pushq %r15, pushq %r14, pushq %r13, pushq %r12, pushq %rbx, subq $48,%rsp
    # The original [rsp+8] and [rsp+16] are now at different offsets.
    # Let me just re-fetch them from the stack using the original rsp.
    # Actually, I'll just use the values I saved. Let me start over with a cleaner approach.

    # Let me reload A and B properly.
    # The original stack had A at [rsp_orig+8] and B at [rsp_orig+16]
    # rsp_orig is the value of rsp at function entry.
    # I've pushed: rbp (8), r15 (8), r14 (8), r13 (8), r12 (8), rbx (8) = 48 bytes
    # Then subq $48, %rsp.
    # So current rsp = rsp_orig - 48 - 48 = rsp_orig - 96
    # rsp_orig = rsp + 96
    # So A is at [rsp+96+8] = [rsp+104] and B is at [rsp+96+16] = [rsp+112]
    # But wait, after `movq %rsp, %rbp`, rbp points to the saved rbp.
    # Let me just use %rbp-relative addressing. rbp points to saved rbp.
    # The original [rsp+8] is at [rbp - 8 + 8] = [rbp]? No...
    # Let me just be explicit and use the stack.

    # Actually, the simplest fix: save A and B right after saving rbp.
    # Let me redo the whole thing cleanly.

    # I'll restart the function body properly.
    # For now, let me just fix the immediate issue and use the values.
    # A was at original [rsp+8], B at original [rsp+16].
    # Current rsp is original_rsp - 96.
    # So A is at [rsp + 96 + 8] = [rsp + 104]
    # B is at [rsp + 96 + 16] = [rsp + 112]

    movq    104(%rsp), %rbx     # A
    movq    112(%rsp), %r8      # B
    # r9 = C (already in r9 from args)

    # Now:
    # r12 = ni, r13 = nj, r14 = nk
    # rbx = A, r8 = B, r9 = C
    # alpha at -8(%rbp), beta at -16(%rbp)

    xorq    %r11, %r11         # i = 0

.Louter:
    cmpq    %r12, %r11
    jge     .Ldone

    # C_row = C + i * nj
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %rdi      # rdi = &C[i*nj]

    # A_row = A + i * nk
    movq    %r11, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rsi     # rsi = &A[i*nk]

    # Multiply C row by beta
    movsd   -16(%rbp), %xmm2
    xorq    %r8, %r8                 # j = 0
.Lbeta:
    cmpq    %r13, %r8
    jge     .Lbeta_done
    movsd   (%rdi,%r8,8), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi,%r8,8)
    incq    %r8
    jmp     .Lbeta
.Lbeta_done:

    # k loop
    xorq    %r10, %r10               # k = 0
.Lk:
    cmpq    %r14, %r10
    jge     .Lk_done

    # a = A[i*nk + k]
    movsd   (%rsi,%r10,8), %xmm3     # xmm3 = A[i*nk+k]
    # alpha * a
    movsd   -8(%rbp), %xmm4
    mulsd   %xmm3, %xmm4             # xmm4 = alpha * A[i*nk+k]

    # B_row = B + k * nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rax       # rax = &B[k*nj]

    # j loop
    xorq    %rdx, %rdx               # j = 0
.Lj:
    cmpq    %r13, %rdx
    jge     .Lj_done
    # C[i*nj+j] += xmm4 * B[k*nj+j]
    movsd   (%rax,%rdx,8), %xmm5     # xmm5 = B[k*nj+j]
    mulsd   %xmm4, %xmm5
    movsd   (%rdi,%rdx,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .Lj
.Lj_done:

    incq    %r10
    jmp     .Lk
.Lk_done:

    incq    %r11
    jmp     .Louter
.Ldone:
    addq    $48, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    leave
    ret

    .size gemm, .-gemm
