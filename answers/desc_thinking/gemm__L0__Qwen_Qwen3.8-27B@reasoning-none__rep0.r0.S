    .file   "gemm.S"
    .globl  gemm
    .type   gemm, @function
    .p2align 4

    # Register plan:
    # r12 = ni, r13 = nj, r14 = nk
    # r15 = C pointer
    # rbx = A pointer
    # r9  = B pointer (original arg, callee-saved? No, r9 is not callee-saved in SysV for this ABI... actually r9 is a caller-saved general reg but the 6th integer arg is in r9. It's not preserved across calls but we don't call anything, so we can use it freely.)
    # Actually in SysV, rbp, rbx, r12-r15 are callee-saved. rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.
    # Since we don't make calls, we can use any register but should preserve callee-saved ones we modify.

    # Let me use:
    # r12 = ni, r13 = nj, r14 = nk
    # r15 = C
    # rbx = A
    # r9  = B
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
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta
    movq    %r9, %rbx          # Save B to rbx temporarily? No, let's use r9 for B
    # Actually r9 has B already. Let's keep B in r9.
    # C is in r9... wait no. arg6 is C in r9. arg7 is A at [rsp+8], arg8 is B at [rsp+16].
    # Let me re-read: System V: int/ptr args: rdi, rsi, rdx, rcx, r8, r9, [rsp+8], [rsp+16]
    # So: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1, C=r9, A=[orig_rsp+8], B=[orig_rsp+16]

    movq    8(%rbp), %rcx      # A (from stack, offset relative to current rbp)
    movq    16(%rbp), %r8      # B

    # Now:
    # r12 = ni, r13 = nj, r14 = nk
    # rcx = A, r8 = B, r9 = C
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
    leaq    (%rcx,%rax,8), %rsi     # rsi = &A[i*nk]

    # Multiply C row by beta
    movsd   -16(%rbp), %xmm2
    xorq    %r10, %r10               # j = 0
.Lbeta:
    cmpq    %r13, %r10
    jge     .Lbeta_done
    mulsd   (%rdi,%r10,8), %xmm2
    movsd   %xmm2, (%rdi,%r10,8)
    incq    %r10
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
    xorq    %r11, %r11               # j = 0  -- wait, r11 is i! Conflict!

    # I need different registers for i, j, k
    # Let me use: i = r11, k = r10, j = r13? No r13 = nj.
    # Use rdx for j.

    xorq    %rdx, %rdx               # j = 0
.Lj:
    cmpq    %r13, %rdx
    jge     .Lj_done
    # C[i*nj+j] += xmm4 * B[k*nj+j]
    movsd   (%rax,%rdx,8), %xmm5     # xmm5 = B[k*nj+j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, (%rdi,%rdx,8)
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
