# ---------------------------------------------------------------------------
#  gemm: C = alpha * A * B + beta * C
#
#  ni, nj, nk : long (all >= 1)
#  alpha, beta: double
#  C (ni x nj, row-major, R+W), A (ni x nk), B (nk x nj)
#
#  System V AMD64:
#    ni=rdi  nj=rsi  nk=rdx  alpha=xmm0  beta=xmm1  C=rcx  A=r8  B=r9
# ---------------------------------------------------------------------------

    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Prologue: save all callee-saved registers we use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # 6 pushes after rbp, stack now 16-byte aligned (call pushed 8, rbp
    # pushed 8 == 16, then 5 more pushes == 40, total 56 but aligned mod 16 == 0
    # actually: entry rsp ≡ 8 (mod 16) after `call`. push rbp → 0. mov.
    # then 5 pushes → 8 (mod 16). We don't need alignment since we don't call.

    # Save all arguments to callee-saved regs
    movq    %rdi, %rbx           # rbx = ni
    movq    %rsi, %r12           # r12 = nj
    movq    %rdx, %r13           # r13 = nk
    movq    %rcx, %r14           # r14 = C (base, unchanged)
    movq    %r8,  %r15           # r15 = A (base, unchanged)
    movq    %r9,  %r11           # r11 = B (base, unchanged; not callee-saved)

    movddup %xmm0, %xmm8         # xmm8 = [alpha, alpha]
    movddup %xmm1, %xmm9         # xmm9 = [beta,  beta ]

    # Precompute 1.0 to test beta == 1
    movsd   .L_one(%rip), %xmm7

    # rdi = i
    xorq    %rdi, %rdi

.Louter_i:
    cmpq    %rbx, %rdi
    jge     .Ldone

    # C_row = C + i*nj*8
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %rsi   # rsi = &C[i][0]

    # A_row = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r10   # r10 = &A[i][0]

    # ---- Step 1: C[i][:] *= beta, skipped if beta == 1 ----
    ucomisd %xmm7, %xmm1
    je      .Lbeta_done
    ucomisd %xmm7, %xmm1           # also skip if beta==1 (already done above)
    # actually we already checked; fall through if not equal

    xorq    %rax, %rax             # j
.Lbeta_j:
    cmpq    %r12, %rax
    jge     .Lbeta_done
    movsd   (%rsi, %rax, 8), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, (%rsi, %rax, 8)
    incq    %rax
    jmp     .Lbeta_j

.Lbeta_done:

    # ---- Step 2: accumulate alpha*A[i][k]*B[k][j] ----
    xorq    %r8, %r8               # r8 = k
.Lk_loop:
    cmpq    %r13, %r8
    jge     .Lk_done

    # B_row = B + k*nj*8
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %r9   # r9 = &B[k][0]

    # coeff = alpha * A[i][k]
    movsd   (%r10, %r8, 8), %xmm13
    mulsd   %xmm0, %xmm13          # xmm13 = alpha * A[i][k]

    xorq    %rax, %rax             # j
.Lj_loop:
    cmpq    %r12, %rax
    jge     .Lj_done

    movsd   (%r9,  %rax, 8), %xmm11   # B[k][j]
    mulsd   %xmm13, %xmm11            # coeff*B[k][j]
    addsd   %xmm11, (%rsi, %rax, 8)   # C[i][j] += ...
    incq    %rax
    jmp     .Lj_loop

.Lj_done:
    incq    %r8
    jmp     .Lk_loop

.Lk_done:
    incq    %rdi
    jmp     .Louter_i

.Ldone:
    popq    %r15
    popq    %r14
    %popq   %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .section .rodata
    .align 8
.L_one:
    .double 1.0

    .text
    .size gemm, .-gemm
