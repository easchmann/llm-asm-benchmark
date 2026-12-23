# gemm: C = alpha * A * B + beta * C
#
# C is ni x nj, A is ni x nk, B is nk x nj, all row-major.
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8  = A
#   %r9  = B
#
# We use scalar FMA (or multiply+add) with SSE2/AVX instructions.
# No AVX-512, no calls to other functions.

.text
.globl gemm
.type gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the arguments in callee-saved registers or on stack
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B

    # Move to callee-saved / local registers
    movq    %rdi, %rbx        # rbx = ni
    movq    %rsi, %r12        # r12 = nj
    movq    %rdx, %r13        # r13 = nk
    movq    %rcx, %r14        # r14 = C
    movq    %r8,  %r15        # r15 = A
    # B is in %r9, save it too
    pushq   %r9
    # Actually, let's re-think. We have 6 callee-saved GPRs: rbx, rbp, r12-r15
    # We need: ni, nj, nk, C, A, B, alpha, beta
    # Let's use:
    #   rbx = ni
    #   r12 = nj
    #   r13 = nk
    #   r14 = C
    #   r15 = A
    #   %r9 = B (it's already in r9, but r9 is caller-saved... we need to save it)
    #
    # Wait, r9 is caller-saved in SysV. So we need to save it on the stack or in a callee-saved reg.
    # Let's use a different mapping:
    #
    # Let me re-plan:
    #   push rbp, rbx, r12, r13, r14, r15 (6 regs)
    #   But we also need to save %r9. Let's push it on the stack.
    #
    # Actually, let me redo the saves properly.

    # I already pushed rbp, rbx, r12, r13, r14, r15 and then pushed r9.
    # That's 7 pushes. Let me fix: pop r9 back and redo.
    popq    %r9               # undo the push of r9, we'll handle it differently

    # Let me restart the register allocation properly:
    # Callee-saved GPRs available: rbx, rbp, r12, r13, r14, r15
    # We need to keep: ni, nj, nk, C, A, B
    # And alpha, beta are in XMM registers (xmm0, xmm1) - these are caller-saved!
    # So we need to save alpha and beta too.

    # Let me save alpha and beta on the stack.
    subq    $16, %rsp         # space for alpha and beta (2 doubles = 16 bytes)
    movsd   %xmm0, 8(%rsp)    # save alpha
    movsd   %xmm1, 0(%rsp)    # save beta

    # Now assign:
    movq    %rdi, %rbx        # rbx = ni
    movq    %rsi, %r12        # r12 = nj
    movq    %rdx, %r13        # r13 = nk
    movq    %rcx, %r14        # r14 = C
    movq    %r8,  %r15        # r15 = A
    # B is in %r9 - need to save in a callee-saved reg
    # But all 6 callee-saved GPRs are used. Let's put B on the stack.
    # Or: let's use rbp for B? But we need rbp for frame.
    # Let me put B on the stack.
    subq    $8, %rsp          # space for B pointer
    movq    %r9, 0(%rsp)      # save B pointer

    # Now we have:
    # rsp:   B pointer
    # rsp+8: beta
    # rsp+16: alpha
    # rbx:   ni
    # r12:   nj
    # r13:   nk
    # r14:   C
    # r15:   A

    # Triple loop: for i in 0..ni-1, for j in 0..nj-1, for k in 0..nk-1
    #   C[i][j] += alpha * A[i][k] * B[k][j]
    # Then: C[i][j] *= alpha ... wait, no.
    # Actually: C[i][j] = alpha * (sum over k of A[i][k]*B[k][j]) + beta * C[i][j]
    # So we compute dot = sum(A[i][k]*B[k][j]), then C[i][j] = alpha*dot + beta*C[i][j]

    # i = 0
    xorq    %r11, %r11        # r11 = i loop variable
    # r11 is caller-saved, that's fine since we're in a local scope.

    .Louter_loop:
    cmpq    %rbx, %r11
    je      .Ldone_i

    # j = 0
    xorq    %r10, %r10        # r10 = j loop variable

    .Lmiddle_loop:
    cmpq    %r12, %r10
    je      .Lnext_i

    # Compute dot product: dot = 0
    # k = 0
    xorq    %rcx, %rcx        # rcx = k loop variable (rcx was clobbered, that's fine)
    movsd   $0.0, %xmm2       # dot = 0.0

    .Linner_loop:
    cmpq    %r13, %rcx
    je      .Linner_done

    # Load A[i][k] = A[i*nk + k] = *(A + i*nk + k)
    # A is in r15, i in r11, nk in r13, k in rcx
    # index = i * nk + k
    movq    %r11, %rax
    imulq   %r13, %rax        # rax = i * nk
    addq    %rcx, %rax        # rax = i * nk + k
    movsd   (%r15,%rax,8), %xmm3   # xmm3 = A[i][k]

    # Load B[k][j] = B[k*nj + j] = *(B + k*nj + j)
    # B is on stack at rsp
    movq    0(%rsp), %rax     # rax = B pointer
    movq    %rcx, %rdx        # rdx = k
    imulq   %r12, %rdx        # rdx = k * nj
    addq    %r10, %rdx        # rdx = k * nj + j
    movsd   (%rax,%rdx,8), %xmm4   # xmm4 = B[k][j]

    # dot += A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm3      # xmm3 = A[i][k] * B[k][j]
    addsd   %xmm3, %xmm2      # xmm2 = dot + product

    incq    %rcx
    jmp     .Linner_loop

    .Linner_done:
    # Now: C[i][j] = alpha * dot + beta * C[i][j]
    # Load C[i][j]
    # C is in r14, i in r11, j in r10, nj in r12
    # index = i * nj + j
    movq    %r11, %rax
    imulq   %r12, %rax        # rax = i * nj
    addq    %r10, %rax        # rax = i * nj + j
    movsd   (%r14,%rax,8), %xmm5   # xmm5 = C[i][j]

    # temp = alpha * dot
    movsd   16(%rsp), %xmm6   # xmm6 = alpha
    mulsd   %xmm2, %xmm6      # xmm6 = alpha * dot

    # temp2 = beta * C[i][j]
    movsd   8(%rsp), %xmm7    # xmm7 = beta
    mulsd   %xmm5, %xmm7      # xmm7 = beta * C[i][j]

    # C[i][j] = alpha * dot + beta * C[i][j]
    addsd   %xmm7, %xmm6      # xmm6 = alpha*dot + beta*C[i][j]

    # Store back to C[i][j]
    movsd   %xmm6, (%r14,%rax,8)

    incq    %r10
    jmp     .Lmiddle_loop

    .Lnext_i:
    incq    %r11
    jmp     .Louter_loop

    .Ldone_i:
    # Epilogue
    addq    $8, %rsp          # pop B pointer
    addq    $16, %rsp         # pop alpha and beta
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
