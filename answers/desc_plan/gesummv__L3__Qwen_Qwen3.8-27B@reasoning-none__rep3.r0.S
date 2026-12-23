    .globl gesummv
    .text
    .p2align 4

gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $8, %rsp

    # %rdi=n, %xmm0=alpha, %xmm1=beta, %rcx=A, %rdx=B, %r9=tmp, x at 16(%rsp), y at 24(%rsp)

    # Move scalar args to GPR to avoid clobbering with movsd of pointers? No, pointers are GPR.
    # Actually, alpha and beta are in xmm0, xmm1. We will move them to xmm2, xmm3.
    # Move pointer args to callee saved regs

    movq    %rdi, %r11          # n
    movq    %rcx, %r12          # A
    movq    %rdx, %r13          # B
    movq    %r9, %r14           # tmp
    movq    16(%rsp), %r15      # x  (offset changed after 10 pushes? No, we used rsp before)
    # Wait, we pushed 10 regs, so original rsp is at 10*8+8(%rsp) = 88(%rsp)
    # Let's re-calc: 
    # push 9 times? 
    # Let's list: r15,r14,r13,r12,rbx,rbp,r11,r10,r9,r8 = 10 pushes
    # So original RSP is at 80(%rsp) relative to current? No.
    # After 10 pushes, RSP = ORIG_RSP - 80.
    # Subq 8 makes RSP = ORIG_RSP - 88.
    # Original args:
    # %rdi, %rsi, %rdx, %rcx, %r8, %r9 (regs)
    # 8(ORIG_RSP), 16(ORIG_RSP) ... stack args
    # So x is at 16(ORIG_RSP) = 16(RSP+88) = 104(%rsp)
    # y is at 24(ORIG_RSP) = 112(%rsp)
    
    movq    104(%rsp), %r15     # x
    movq    112(%rsp), %rbp     # y
    
    # Save alpha and beta to xmm registers
    # We can use xmm2, xmm3 or keep in xmm0,1.
    # We need xmm0/1 for vector ops? Yes, we use ymm0 for accumulator.
    # So move alpha -> xmm2, beta -> xmm3? Or scalar regs.
    # Let's use xmm2 for alpha, xmm3 for beta.
    movsd   %xmm0, -48(%rsp)    # Save alpha to stack? No, use xmm regs.
    # But we can't use movsd from xmm to xmm easily? vmovsd %xmm0, %xmm2
    vmovsd  %xmm0, %xmm2        # alpha
    vmovsd  %xmm1, %xmm3        # beta
    
    # Compute stride = n * 8
    movq    %r11, %r8
    shlq    $3, %r8             # stride = n * 8
    
    # Pointers for Phase 1
    movq    %r12, %rax          # pA
    movq    %r14, %rcx          # pTmp
    movq    %r11, %rdx          # outer counter i
    
    # Zero out vectors?
    # We'll init in loop.
    
.phase1_outer:
    testq   %rdx, %rdx
    je      .phase1_done
    
    # Initialize
    vpxor   %ymm0, %ymm0        # vacc = 0
    vpxor   %xmm1, %xmm1        # rem_sum = 0
    movq    %r11, %r10          # inner counter j = n
    leaq    (0), %rbx           # dummy? no.
    movq    %rax, %r9           # pA_curr
    movq    %r15, %r11          # wait r11 is n.
    movq    %r15, %rsi          # px_curr = x
    
    # Vector inner loop: j >= 4
    # We need at least 4 elements.
    cmpq    $4, %r10
    jb      .p1_scalar_loop
    
.p1_vec_loop:
    vmovapd (%r9), %ymm1        # A[i][j..j+3]
    vmovapd (%rsi), %ymm2       # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p1_vec_loop
    
.p1_scalar_loop:
    # rem_sum += A[p] * x[p]
    # j > 0
    cmpq    $0, %r10
    je      .p1_reduce
    
.p1_scalar_step:
    movsd   (%r9), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0        # add to low lane of vacc? 
    # Wait, we stored rem_sum in xmm1 previously. 
    # Let's keep rem_sum in xmm1. 
    # In .p1_scalar_loop start, we should have moved rem_sum to xmm1.
    # Actually, I used xmm0 for vacc. 
    # Let's be consistent.
    # vacc is ymm0.
    # rem_sum is a scalar double. Let's keep it in xmm1 (low 64 bits).
    # Initialize xmm1 to 0.
    # In .p1_scalar_step:
    #   load A, x, mul, add to xmm1.
    # But I wrote "addsd %xmm1, %xmm0" above which is wrong.
    # Let's fix the logic in the code generation below.
    
    # I will rewrite the loop body carefully in the final code block.
    # Here is the corrected logic flow:
    # 1. pA_curr = r9, px_curr = rsi
    # 2. rem_sum in xmm1 (init 0)
    # 3. vec loop: ymm1 = A; ymm2 = x; ymm0 += ymm1*ymm2
    # 4. scalar loop: xmm1 += A[p]*x[p]
    # 5. reduce ymm0 to scalar, add xmm1, store.
    
    # I will generate the code directly now, ensuring correctness.
    # The previous sketch had a register conflict/bug in the scalar step.
    
    # I'll just write the full implementation in the final block.
    
    .globl gesummv
    .text
    .p2align 4
gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $8, %rsp

    # Args:
    # %rdi=n, %xmm0=alpha, %xmm1=beta
    # %rcx=A, %rdx=B, %r9=tmp
    # 8(ORIG_RSP)=x, 16(ORIG_RSP)=y
    
    # Save args to callee saved / local
    movq    %rdi, %r11          # n
    movq    %rcx, %r12          # A
    movq    %rdx, %r13          # B
    movq    %r9, %r14           # tmp
    movq    80(%rsp), %r15      # x (offset 8 from orig, orig is 80 from curr? 
                                 # 10 pushes = 80. +8 sub = 88. Orig RSP is at 88(%rsp).
                                 # x is 8(Orig) = 96(%rsp). y is 16(Orig) = 104(%rsp).
    # Let's re-verify stack layout.
    # push r15 (rsp-8)
    # ...
    # push r8 (rsp-80)
    # subq 8 (rsp-88)
    # Original RSP is at rsp+88.
    # Arg 6 (x) is at [Orig_RSP + 8] = rsp + 88 + 8 = rsp + 96.
    # Arg 7 (y) is at [Orig_RSP + 16] = rsp + 88 + 16 = rsp + 104.
    
    movq    96(%rsp), %r15      # x
    movq    104(%rsp), %rbp     # y
    
    # Scalars
    vmovsd  %xmm0, %xmm2        # alpha
    vmovsd  %xmm1, %xmm3        # beta
    
    # Stride
    movq    %r11, %r8
    shlq    $3, %r8             # stride = n*8
    
    # Phase 1: tmp = A * x
    movq    %r12, %rax          # pA_row
    movq    %r14, %rcx          # pTmp
    movq    %r11, %rdx          # i
    
.phase1_outer:
    testq   %rdx, %rdx
    je      .phase1_done
    
    # Init accumulators
    vpxor   %ymm0, %ymm0        # vacc
    vpxor   %xmm1, %xmm1        # rem_sum
    
    movq    %r11, %r10          # j
    movq    %rax, %r9           # pA_curr
    movq    %r15, %rsi          # px_curr
    
    # Vector Loop
    cmpq    $4, %r10
    jb      .p1_scalar
    
.p1_vec:
    vmovapd (%r9), %ymm4
    vmovapd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p1_vec
    
.p1_scalar:
    cmpq    $0, %r10
    je      .p1_reduce
    
.p1_scalar_loop:
    movsd   (%r9), %xmm4
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1        # rem_sum += ...
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jne     .p1_scalar_loop
    
.p1_reduce:
    # Horizontal sum of ymm0
    vextractf128 %xmm4, %ymm0, 1   # high 128: [D2, D3]
    vaddpd  %xmm4, %xmm0, %xmm0    # low 128 + high 128: [D0+D2, D1+D3]
    vshufpd $1, %xmm0, %xmm0, %xmm0 # [D1+D3, D0+D2, ...]
    vaddsd  %xmm0, %xmm0, %xmm0    # (D0+D2) + (D1+D3) in lane 0?
    # vaddsd adds low 64 bits of source to low 64 bits of dest.
    # After vshufpd $1:
    # Lane 0: D1+D3
    # Lane 1: D0+D2
    # vaddsd %xmm0, %xmm0, %xmm0 adds Lane 1 to Lane 0.
    # Result Lane 0: (D1+D3) + (D0+D2). Correct.
    
    # Add rem_sum
    addsd   %xmm1, %xmm0
    
    # Store to tmp
    movsd   %xmm0, (%rcx)
    
    # Next row
    addq    %r8, %rax           # pA_row += stride
    addq    $8, %rcx            # pTmp += 8
    decq    %rdx                # i--
    jmp     .phase1_outer
    
.phase1_done:
    
    # Phase 2: y = alpha * tmp + beta * (B * x)
    movq    %r13, %rax          # pB_row
    movq    %r14, %rcx          # pTmp (reset to start)
    movq    %rbp, %r15          # pY
    movq    %r11, %rdx          # i
    
.phase2_outer:
    testq   %rdx, %rdx
    je      .done
    
    # Compute dot product of B[i] and x
    vpxor   %ymm0, %ymm0        # vacc
    vpxor   %xmm1, %xmm1        # rem_sum
    
    movq    %r11, %r10          # j
    movq    %rax, %r9           # pB_curr
    movq    %r15, %rsi          # px_curr (x pointer, re-use r15? No, r15 is pY)
    movq    96(%rsp), %rsi      # x base again? Or save x base in reg.
    # Let's save x base in a reg for speed.
    # We already have x in r15? No, r15 is y in phase 2.
    # Let's reload x base to rsi each time or keep in a reg.
    # Let's use r15 for y, and we can load x base into rsi at start of phase 2.
    # Actually, I set rsi to px_curr above. Let's just load x base.
    movq    96(%rsp), %rsi      # px_curr = x
    
.p2_vec_loop:
    cmpq    $4, %r10
    jb      .p2_scalar
    
.p2_vec:
    vmovapd (%r9), %ymm4
    vmovapd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p2_vec
    
.p2_scalar:
    cmpq    $0, %r10
    je      .p2_reduce
    
.p2_scalar_loop:
    movsd   (%r9), %xmm4
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jne     .p2_scalar_loop
    
.p2_reduce:
    vextractf128 %xmm4, %ymm0, 1
    vaddpd  %xmm4, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm0, %xmm0
    addsd   %xmm1, %xmm0        # val_B is in xmm0
    
    # Load tmp[i]
    movsd   (%rcx), %xmm4       # tmp_val
    
    # Compute: y[i] = alpha * tmp[i] + beta * val_B
    # xmm2 = alpha, xmm3 = beta
    mulsd   %xmm2, %xmm4        # tmp_val * alpha
    mulsd   %xmm3, %xmm0        # val_B * beta
    addsd   %xmm0, %xmm4        # sum
    
    # Store to y[i]
    movsd   %xmm4, (%r15)
    
    # Advance pointers
    addq    %r8, %rax           # pB_row += stride
    addq    $8, %rcx            # pTmp += 8
    addq    $8, %r15            # pY += 8
    decq    %rdx
    jmp     .phase2_outer
    
.done:
    addq    $8, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
