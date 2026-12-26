    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp

    # Save all arguments to stack to free up registers
    # First 6 args: rdi, rsi, rdx, rcx, r8, r9 (plus xmm0, xmm1)
    # Stack args: tmp at 16(%rbp), A at 24(%rbp), B at 32(%rbp), C at 40(%rbp), D at 48(%rbp)
    # But we've pushed 6 regs, so offset changes. Let's use rbp after setup.
    
    # Actually, let's just save everything we need on stack right after the prologue
    subq    $128, %rsp          # enough space for locals

    # Save integer arguments
    movq    %rdi, 0(%rsp)       # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8, 32(%rsp)       # tmp
    movq    %r9, 40(%rsp)       # A
    # Stack args after 6 pushes: 
    # original stack: [return addr] [tmp] [A] [B] [C] [D]
    # after 6 pushes: [return addr] [tmp] [A] [B] [C] [D] ... but pushed below
    # Let's re-evaluate: we pushed rbx, r12, r13, r14, r15, rbp in that order
    # After pushing rbp, rsp points to saved rbp. 
    # Original args on stack (starting from rbp+16 after push rbp):
    # rbp+16 = tmp, rbp+24 = A, rbp+32 = B, rbp+40 = C, rbp+48 = D
    
    # Since we pushed 6 regs, the addresses are:
    # rbp+16+6*8 = rbp+64 for tmp? No, that's wrong.
    # Actually, we pushed rbp first, so after push rbp, rsp = original_rsp - 8*7 (since we pushed 6 regs + rbp)
    # Let's just use fixed offsets from rbp after push rbp.
    
    # Actually, let me simplify: I'll store all needed arguments in registers I can freely clobber,
    # and use only a few fixed registers for loop indices.
    
    # Since we can clobber caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, and xmm0-xmm15
    # We can use those for all computations. Let's rewrite from scratch.

    # But we must preserve rbx, rbp, r12-r15 (callee-saved). We should not use them.
    # We'll use only: rax, rcx, rdx, rsi, rdi, r8-r11, and xmm regs.

    # Actually the previous code crashed partly because it used r10, r11 as loop variables
    # but those are caller-saved and fine. The callee-saved issue was that I pushed them and then
    # didn't pop correctly? Let me check: I pushed rbx, r12-r15, rbp, but in the epilogue I only
    # popped r15, r14, r13, r12, rbx, rbp - that's correct. But the crash suggests something else.
    
    # The real issue might be that I used rbp as frame pointer and then also used it in calculations,
    # but then modified rsp incorrectly? Or maybe the stack alignment was off.
    
    # Let me rewrite in a clearer way, using caller-saved registers only and a proper stack frame.

    # We need to be careful with the System V calling convention:
    # First 6 integer args: rdi, rsi, rdx, rcx, r8, r9
    # First 2 FP args: xmm0, xmm1
    # 7th+ arg on stack at [rsp+8] after return addr

    # I'll use:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
    # Stack: [rbp+16]=B, [rbp+24]=C, [rbp+32]=D

    pushq   %rbp
    movq    %rsp, %rbp
    # Now rbp points to saved rbp, return addr at rbp+8
    # Arguments B, C, D at rbp+16, rbp+24, rbp+32

    # We'll use a simple approach: compute tmp = alpha*A*B (ni x nj),
    # then D = tmp*C + beta*D (ni x nl).
    # We'll use only caller-saved registers for all work.

    # Allocate some stack space for saved loop variables to avoid clobbering.
    # We need to preserve values across function calls? No calls. So we can use registers freely.
    # But we must not clobber the saved arguments if we need them later.

    # Strategy: save all arguments on stack, then use registers for computation.

    subq    $64, %rsp           # allocate 8 doubles + some for temp storage
    # Layout:
    # [rbp-8]  = ni
    # [rbp-16] = nj
    # [rbp-24] = nk
    # [rbp-32] = nl
    # [rbp-40] = tmp pointer
    # [rbp-48] = A pointer
    # [rbp-56] = B pointer
    # [rbp-64] = C pointer
    # [rbp-72] = D pointer
    # [rbp-80] = alpha
    # [rbp-88] = beta

    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)
    movq    %r8, -40(%rbp)      # tmp
    movq    %r9, -48(%rbp)      # A
    movq    16(%rbp), %rax      # B
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax      # C
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax      # D
    movq    %rax, -72(%rbp)
    movsd   %xmm0, -80(%rbp)    # alpha
    movsd   %xmm1, -88(%rbp)    # beta

    # Now we can use all caller-saved registers freely.

    # Phase 1: tmp = alpha * A * B
    movq    -8(%rbp), %rax      # ni
    testq   %rax, %rax
    jle     .Ldone_tmp
    xorl    %ecx, %ecx          # i = 0
.Li_loop:
    cmpq    %rax, %rcx
    jge     .Ldone_tmp
    movq    -16(%rbp), %rdx     # nj
    testq   %rdx, %rdx
    jle     .Lnext_i
    xorl    %r8d, %r8d          # j = 0
.Lj_loop:
    cmpq    %rdx, %r8
    jge     .Lnext_i
    # Dot product sum = 0
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -24(%rbp), %r9      # nk
    testq   %r9, %r9
    jle     .Lstore_tmp
    xorl    %r10d, %r10d        # k = 0
.Lk_loop:
    cmpq    %r9, %r10
    jge     .Lstore_tmp
    # A[i*nk + k]
    movq    -24(%rbp), %r11     # nk
    imulq   %rcx, %r11          # i*nk
    addq    %r10, %r11          # i*nk + k
    movq    -48(%rbp), %rsi     # A
    vmovsd  (%rsi,%r11,8), %xmm0
    # B[k*nj + j]
    movq    -16(%rbp), %r11     # nj
    imulq   %r10, %r11          # k*nj
    addq    %r8, %r11           # k*nj + j
    movq    -56(%rbp), %rsi     # B
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    jmp     .Lk_loop
.Lstore_tmp:
    # multiply by alpha
    movsd   -80(%rbp), %xmm0
    vmulsd  %xmm0, %xmm2, %xmm2
    # tmp[i*nj + j] = result
    movq    -16(%rbp), %r11     # nj
    imulq   %rcx, %r11          # i*nj
    addq    %r8, %r11           # i*nj + j
    movq    -40(%rbp), %rsi     # tmp
    vmovsd  %xmm2, (%rsi,%r11,8)
    incq    %r8
    jmp     .Lj_loop
.Lnext_i:
    incq    %rcx
    jmp     .Li_loop
.Ldone_tmp:

    # Phase 2: D = tmp*C + beta*D
    movq    -8(%rbp), %rax      # ni
    testq   %rax, %rax
    jle     .Ldone
    xorl    %ecx, %ecx          # i = 0
.Li2_loop:
    cmpq    %rax, %rcx
    jge     .Ldone
    movq    -32(%rbp), %rdx     # nl
    testq   %rdx, %rdx
    jle     .Lnext_i2
    xorl    %r8d, %r8d          # l = 0
.Ll_loop:
    cmpq    %rdx, %r8
    jge     .Lnext_i2
    # sum = 0
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -16(%rbp), %r9      # nj
    testq   %r9, %r9
    jle     .Lstore_d
    xorl    %r10d, %r10d        # j = 0
.Lj2_loop:
    cmpq    %r9, %r10
    jge     .Lstore_d
    # tmp[i*nj + j]
    movq    -16(%rbp), %r11
    imulq   %rcx, %r11          # i*nj
    addq    %r10, %r11          # i*nj + j
    movq    -40(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm0
    # C[j*nl + l]
    movq    -32(%rbp), %r11
    imulq   %r10, %r11          # j*nl
    addq    %r8, %r11           # j*nl + l
    movq    -64(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    jmp     .Lj2_loop
.Lstore_d:
    # D[i*nl + l] = sum + beta*old_D
    movq    -32(%rbp), %r11
    imulq   %rcx, %r11          # i*nl
    addq    %r8, %r11           # i*nl + l
    movq    -72(%rbp), %rsi     # D
    vmovsd  (%rsi,%r11,8), %xmm0
    movsd   -88(%rbp), %xmm1    # beta
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)
    incq    %r8
    jmp     .Ll_loop
.Lnext_i2:
    incq    %rcx
    jmp     .Li2_loop
.Ldone:

    # Epilogue
    addq    $64, %rsp
    popq    %rbp
    ret
    .size mm2, .-mm2
