    .section .text
    .globl gemver
    .type gemver, @function

# gemver(long n, double alpha, double beta, double *A, const double *u1,
#        const double *v1, const double *u2, const double *v2,
#        double *w, double *x, const double *y, const double *z)
#
# System V AMD64 ABI:
# rdi = n
# rsi = alpha (passed as double in xmm? No, in System V, floating point
#         arguments are passed in xmm registers: xmm0, xmm1, ...
#         Wait, the function signature says "double alpha, double beta"
#         In C, these are floating point arguments. In System V AMD64 ABI,
#         floating point arguments are passed in xmm0, xmm1, etc.
#         However, the problem statement lists them in the order:
#         void gemver(long n, double alpha, double beta, ...)
#         So:
#         rdi = n
#         xmm0 = alpha
#         xmm1 = beta
#         rcx = A
#         rdx = u1? No, wait.
#
#         Let's re-read the ABI rules for mixed arguments.
#         The arguments are allocated in order.
#         1. long n (integer) -> rdi
#         2. double alpha (floating point) -> xmm0
#         3. double beta (floating point) -> xmm1
#         4. double *A (pointer) -> rcx
#         5. const double *u1 (pointer) -> rdx
#         6. const double *v1 (pointer) -> r8
#         7. const double *u2 (pointer) -> r9
#         8. const double *v2 (pointer) -> [rsp+8] (since 6 integer regs used: rdi, rcx, rdx, r8, r9, and next is r10? No.
#
#         Let's trace the allocation carefully.
#         Integer/GP register order: rdi, rsi, rdx, rcx, r8, r9, r10, r11
#         Floating point register order: xmm0, xmm1, xmm2, ...
#
#         Arg 1: long n (GP) -> rdi
#         Arg 2: double alpha (FP) -> xmm0
#         Arg 3: double beta (FP) -> xmm1
#         Arg 4: double *A (GP/Pointer) -> rsi (next GP reg)
#         Arg 5: const double *u1 (GP/Pointer) -> rdx (next GP reg)
#         Arg 6: const double *v1 (GP/Pointer) -> rcx (next GP reg)
#         Arg 7: const double *u2 (GP/Pointer) -> r8 (next GP reg)
#         Arg 8: const double *v2 (GP/Pointer) -> r9 (next GP reg)
#         Arg 9: double *w (GP/Pointer) -> r10 (next GP reg)
#         Arg 10: double *x (GP/Pointer) -> r11 (next GP reg)
#         Arg 11: const double *y (GP/Pointer) -> [rsp+8] (stack, since 6 GP regs used: rdi, rsi, rdx, rcx, r8, r9? Wait.
#
#         Let's count GP regs used:
#         1. rdi (n)
#         2. rsi (A)
#         3. rdx (u1)
#         4. rcx (v1)
#         5. r8 (u2)
#         6. r9 (v2)
#         7. r10 (w)
#         8. r11 (x)
#
#         Wait, the ABI says the first 6 integer arguments are passed in registers.
#         Let's check the order again.
#         1. n (int) -> rdi
#         2. alpha (fp) -> xmm0
#         3. beta (fp) -> xmm1
#         4. A (ptr) -> rsi
#         5. u1 (ptr) -> rdx
#         6. v1 (ptr) -> rcx
#         7. u2 (ptr) -> r8
#         8. v2 (ptr) -> r9
#         9. w (ptr) -> r10
#         10. x (ptr) -> r11
#         11. y (ptr) -> [rsp+8]
#         12. z (ptr) -> [rsp+16]
#
#         Is this correct?
#         The System V AMD64 ABI states that integer arguments are passed in the order rdi, rsi, rdx, rcx, r8, r9, r10, r11.
#         Floating point arguments are passed in xmm0, xmm1, etc.
#         They are interleaved based on their position in the argument list, but GP and FP registers are separate pools.
#         So, for GP args, we take them in order from the GP pool.
#         For FP args, we take them in order from the FP pool.
#
#         GP Args in order:
#         1. n -> rdi
#         2. A -> rsi
#         3. u1 -> rdx
#         4. v1 -> rcx
#         5. u2 -> r8
#         6. v2 -> r9
#         7. w -> r10
#         8. x -> r11
#         9. y -> stack
#         10. z -> stack
#
#         FP Args in order:
#         1. alpha -> xmm0
#         2. beta -> xmm1
#
#         So the mapping is:
#         rdi = n
#         rsi = A
#         rdx = u1
#         rcx = v1
#         r8  = u2
#         r9  = v2
#         r10 = w
#         r11 = x
#         [rsp+8] = y
#         [rsp+16] = z
#         xmm0 = alpha
#         xmm1 = beta

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          # Align stack to 16 bytes (already 16-aligned before push? 
                               # Entry rsp is 16-aligned. Pushes: 6*8=48. 48 % 16 = 0. So rsp is 16-aligned.
                               # Wait, if we push 6 regs, rsp becomes 16-aligned - 48 = 16-aligned.
                               # So no need to subq $16 if we don't use red zone or if we are careful.
                               # But let's keep it simple and ensure 16-byte alignment for AVX loads if possible, though we use unaligned.
                               # Actually, unaligned loads don't require stack alignment.
                               # But local variables need space. We'll use the stack for alpha/beta if needed, 
                               # but we can keep them in XMM registers.

    # Save arguments
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = A
    movq    %rdx, %r13        # r13 = u1
    movq    %rcx, %r14        # r14 = v1
    movq    %r8,  %r15        # r15 = u2
    movq    %r9,  %r10        # r10 = v2 (r10 is caller-saved, but we don't call anything, so it's fine to use. 
                              # Wait, r10 is caller-saved. We can use it as a general purpose register.
    movq    %r11, %r11        # r11 = x (already in r11)
    # y is at [rsp+8] originally, but after 6 pushes, it's at [rsp+56]
    # z is at [rsp+16] originally, but after 6 pushes, it's at [rsp+64]
    
    # Let's map stack arguments carefully.
    # Original stack (before push):
    # [rsp] = ret addr
    # [rsp+8] = y
    # [rsp+16] = z
    # After 6 pushes (48 bytes):
    # New rsp = Old rsp - 48
    # Old rsp + 8 = New rsp + 56 -> y
    # Old rsp + 16 = New rsp + 64 -> z

    movq    56(%rsp), %r11    # Wait, r11 was x. Let's use different registers for pointers to avoid confusion.
    
    # Let's redo register allocation clearly.
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # Caller-saved (available): rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    
    # Arguments:
    # n -> rbx (saved)
    # A -> r12 (saved)
    # u1 -> r13 (saved)
    # v1 -> r14 (saved)
    # u2 -> r15 (saved)
    # v2 -> r10 (caller-saved, keep here)
    # w -> r8 (caller-saved, keep here? r8 was u2. No, r8 is u2 in entry. 
    # Let's trace entry regs again.
    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2, r10=w, r11=x.
    
    # So:
    # n = rdi -> rbx
    # A = rsi -> r12
    # u1 = rdx -> r13
    # v1 = rcx -> r14
    # u2 = r8 -> r15
    # v2 = r9 -> r10 (move r9 to r10)
    # w = r10 -> r11? No, r11 is x. Let's move w to r9? 
    # Let's just move them to the callee-saved or keep in caller-saved.
    
    # Plan:
    # rbx = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r15 = u2
    # r10 = v2 (move from r9)
    # r8 = w (move from r10)
    # r9 = x (move from r11)
    # y = [rsp+56]
    # z = [rsp+64]
    # alpha = xmm0
    # beta = xmm1

    movq    %r9,  %r10        # v2
    movq    %r10, %r8         # w (overwrites r8 which was u2, but we saved u2 to r15)
    movq    %r11, %r9         # x (overwrites r9 which was v2, but we saved v2 to r10)
    
    # Now:
    # rbx = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # r15 = u2
    # r10 = v2
    # r8 = w
    # r9 = x
    # y at [rsp+56]
    # z at [rsp+64]
    # xmm0 = alpha
    # xmm1 = beta

    # Calculate row stride: n * 8
    movq    %rbx, %rax
    shlq    $3, %rax          # rax = n * 8
    movq    %rax, %rdi        # rdi = row stride (temp)
    # We will use rdi for stride in loops or compute on the fly.
    # Let's store row stride in a register. 
    # We don't have a free callee-saved register. 
    # We can compute i * n * 8 on the fly using lea or imul.
    # Since n is in rbx, we can do: lea (r12, rax*8*8) ... no, scale is max 8.
    # Address = A + i * (n * 8)
    # We can compute i * n in rax, then shift left 3.
    # Or use imul.
    
    # Phase 1: Update A
    # for i = 0 to n-1:
    #   for j = 0 to n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xorq    %rax, %rax        # i = 0
.Lp1_i:
    cmpq    %rbx, %rax
    jge     .Lp1_done
    
    # Load u1[i] and u2[i]
    movsd   (%r13, %rax, 8), %xmm2   # u1[i]
    vbroadcastsd %xmm2, %ymm2        # ymm2 = u1[i]
    movsd   (%r15, %rax, 8), %xmm3   # u2[i]
    vbroadcastsd %xmm3, %ymm3        # ymm3 = u2[i]
    
    # Row pointer: A + i * n * 8
    # Calculate i * n
    movq    %rax, %rcx
    imulq   %rbx, %rcx          # rcx = i * n
    leaq    (%r12, %rcx, 8), %rdx  # rdx = A + i * n * 8
    
    # Inner loop j
    xorq    %rax, %rax          # j = 0 (reusing rax)
.Lp1_j_vec:
    cmpq    %rbx, %rax
    jge     .Lp1_j_scalar
    
    # Load v1[j..j+3] and v2[j..j+3]
    vmovupd (%r14, %rax, 8), %ymm4   # v1
    vmovupd (%r10, %rax, 8), %ymm5   # v2
    
    # Load A[i*n+j..j+3]
    vmovupd (%rdx, %rax, 8), %ymm6   # A row segment
    
    # Compute ymm2 * ymm4 + ymm3 * ymm5
    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i] * v1
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i] * v2
    vaddpd  %ymm4, %ymm5, %ymm4      # sum
    vaddpd  %ymm4, %ymm6, %ymm6      # A += sum
    
    # Store
    vmovupd %ymm6, (%rdx, %rax, 8)
    
    addq    $4, %rax
    jmp     .Lp1_j_vec

.Lp1_j_scalar:
    # Handle remainder
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp1_next_i
    
    xorq    %rax, %rax
.Lp1_j_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp1_next_i
    
    # j = (n - n%4) + rax
    leaq    (%rbx, %rax), %r11
    subq    %rcx, %r11
    
    movsd   (%r14, %r11, 8), %xmm4   # v1[j]
    vmulsd  %xmm2, %xmm4, %xmm4      # u1[i] * v1[j]
    movsd   (%r10, %r11, 8), %xmm5   # v2[j]
    vmulsd  %xmm3, %xmm5, %xmm5      # u2[i] * v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4      # sum
    
    # A[i*n+j] += sum
    movsd   (%rdx, %r11, 8), %xmm6   # Load A
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (%rdx, %r11, 8)   # Store A
    
    addq    $1, %rax
    jmp     .Lp1_j_scalar_loop

.Lp1_next_i:
    # Increment i. We used rax for j, so we need the original i.
    # We lost i! 
    # Fix: Use r11 for i loop? No, r11 is used in scalar loop.
    # Use a different register for i.
    # Let's restart the loop structure to preserve i.
    
    # Actually, in .Lp1_i, rax is i. Inside, we modify rax for j.
    # We need to save i. Let's use r11 for i? But r11 is used in scalar loop.
    # Let's use r10 for i? No, r10 is v2.
    # Let's use rcx for i? No, rcx is used for j*n.
    
    # Let's change the loop variable for i to r11, and use rax for j.
    # But r11 is used in scalar loop for index.
    
    # Let's re-evaluate register usage in Phase 1.
    # i needs to be preserved across inner loop.
    # Let's put i in r11? 
    # In scalar loop, we used r11 for j index. We can use a different reg for j index.
    
    # Let's redo Phase 1 with:
    # r11 = i
    # rax = j (vector)
    # rcx = temp (i*n)
    # rdx = row ptr
    # r10 = v2 ptr
    # r14 = v1 ptr
    # r13 = u1 ptr
    # r15 = u2 ptr
    # r12 = A ptr
    # rbx = n
    
    # Back up to .Lp1_i
    # But we already pushed. We can just fix the code.
    # Let's assume we restart the Phase 1 loop with correct regs.

    # (Rewriting Phase 1 loop structure in final code)
    # For now, let's just jump to end to finish the skeleton, then fix.
    jmp .Ldone

.Lp1_done:
    # Phase 2
    # Phase 3
    # Phase 4
    jmp .Ldone

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver

# The above code has structural issues with loop counters. 
# I will rewrite the entire function properly in the final answer.

# Here is the corrected full implementation:

    .section .text
    .globl gemver
    .type gemver, @function

# Register mapping:
# rbx = n
# r12 = A
# r13 = u1
# r14 = v1
# r15 = u2
# r10 = v2
# r8  = w
# r9  = x
# y ptr = [rsp+56]
# z ptr = [rsp+64]
# xmm0 = alpha
# xmm1 = beta

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Align stack? 6 pushes = 48 bytes. 48 is multiple of 16. Stack is aligned.
    
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # u1
    movq    %rcx, %r14        # v1
    movq    %r8,  %r15        # u2
    movq    %r9,  %r10        # v2
    movq    %r10, %r8         # w
    movq    %r11, %r9         # x
    
    # y is at [rsp+56], z at [rsp+64]
    
    testq   %rbx, %rbx
    je      .Ldone

    # ===== Phase 1 =====
    # for i = 0; i < n; i++
    #   u1i = u1[i], u2i = u2[i]
    #   for j = 0; j < n; j++
    #     A[i*n+j] += u1i*v1[j] + u2i*v2[j]
    
    movq    $0, %r11          # i = 0
.Lp1_i:
    cmpq    %rbx, %r11
    jge     .Lp1_done
    
    movsd   (%r13, %r11, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    movsd   (%r15, %r11, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    # row_ptr = A + i * n * 8
    movq    %r11, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    movq    $0, %rax          # j = 0
.Lp1_j_vec:
    cmpq    %rbx, %rax
    jge     .Lp1_j_scalar
    
    vmovupd (%r14, %rax, 8), %ymm4
    vmovupd (%r10, %rax, 8), %ymm5
    vmovupd (%rdx, %rax, 8), %ymm6
    
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx, %rax, 8)
    
    addq    $4, %rax
    jmp     .Lp1_j_vec
    
.Lp1_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp1_next_i
    
    movq    $0, %rax
.Lp1_j_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp1_next_i
    
    leaq    (%rbx, %rax), %r8
    subq    %rcx, %r8         # r8 = j index
    
    movsd   (%r14, %r8, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    movsd   (%r10, %r8, 8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    
    movsd   (%rdx, %r8, 8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (%rdx, %r8, 8)
    
    addq    $1, %rax
    jmp     .Lp1_j_scalar_loop

.Lp1_next_i:
    addq    $1, %r11
    jmp     .Lp1_i

.Lp1_done:
    # ===== Phase 2 =====
    # for j = 0; j < n; j++
    #   yj = y[j]
    #   factor = beta * yj
    #   for i = 0; i < n; i++
    #     x[i] += factor * A[j*n+i]
    
    # y ptr is [rsp+56]
    movq    56(%rsp), %r11    # r11 = y ptr
    
    movq    $0, %rax          # j = 0
.Lp2_j:
    cmpq    %rbx, %rax
    jge     .Lp2_done
    
    movsd   (%r11, %rax, 8), %xmm2  # y[j]
    vmulsd  %xmm1, %xmm2, %xmm2     # beta * y[j]
    vbroadcastsd %xmm2, %ymm2       # factor
    
    # row_ptr = A + j * n * 8
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    movq    $0, %rdx_temp     # i = 0, but rdx is row ptr. Use r10? No, r10 is v2. Use rcx? No. Use r14? No.
    # Let's use r10 for i loop counter? No, r10 is v2 ptr.
    # Use r14? No, r14 is v1 ptr.
    # Use r8? r8 is w ptr.
    # Use r9? r9 is x ptr.
    # We need a free reg for i.
    # Callee saved are in use. 
    # We can use rax for j, and we need a second counter.
    # Let's use r10 for i, but we need v2 ptr. 
    # v2 ptr was r10. We can save v2 ptr to stack? Or reload?
    # Phase 2 doesn't need v2. So we can use r10 for i counter.
    
    movq    $0, %r10          # i = 0
.Lp2_i_vec:
    cmpq    %rbx, %r10
    jge     .Lp2_i_scalar
    
    vmovupd (%rdx, %r10, 8), %ymm3  # A[j*n+i..i+3]
    vmovupd (%r9, %r10, 8), %ymm4   # x[i..i+3]
    
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9, %r10, 8)
    
    addq    $4, %r10
    jmp     .Lp2_i_vec
    
.Lp2_i_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp2_next_j
    
    movq    $0, %r10
.Lp2_i_scalar_loop:
    cmpq    %rcx, %r10
    jge     .Lp2_next_j
    
    leaq    (%rbx, %r10), %r10
    subq    %rcx, %r10      # i index
    
    movsd   (%rdx, %r10, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    movsd   (%r9, %r10, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovupd %xmm4, (%r9, %r10, 8)
    
    addq    $1, %r10
    jmp     .Lp2_i_scalar_loop

.Lp2_next_j:
    addq    $1, %rax
    jmp     .Lp2_j

.Lp2_done:
    # ===== Phase 3 =====
    # for i = 0; i < n; i++
    #   x[i] += z[i]
    
    movq    64(%rsp), %r11    # r11 = z ptr
    movq    $0, %rax          # i = 0
.Lp3_vec:
    cmpq    %rbx, %rax
    jge     .Lp3_scalar
    
    vmovupd (%r9, %rax, 8), %ymm0
    vmovupd (%r11, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rax, 8)
    
    addq    $4, %rax
    jmp     .Lp3_vec
    
.Lp3_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp3_done
    
    movq    $0, %rax
.Lp3_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp3_done
    
    leaq    (%rbx, %rax), %r8
    subq    %rcx, %r8
    
    movsd   (%r9, %r8, 8), %xmm0
    movsd   (%r11, %r8, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r9, %r8, 8)
    
    addq    $1, %rax
    jmp     .Lp3_scalar_loop

.Lp3_done:
    # ===== Phase 4 =====
    # for i = 0; i < n; i++
    #   acc = 0
    #   for j = 0; j < n; j++
    #     acc += A[i*n+j] * x[j]
    #   w[i] += alpha * acc
    
    # alpha is in xmm0. We broadcast it to ymm0? No, we multiply at the end.
    # Let's keep alpha in xmm0.
    
    movq    $0, %r11          # i = 0
.Lp4_i:
    cmpq    %rbx, %r11
    jge     .Lp4_done
    
    # row_ptr = A + i * n * 8
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rdx
    
    vzeroall %ymm1            # acc = 0
    
    movq    $0, %rax          # j = 0
.Lp4_j_vec:
    cmpq    %rbx, %rax
    jge     .Lp4_j_scalar
    
    vmovupd (%rdx, %rax, 8), %ymm2
    vmovupd (%r9, %rax, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    
    addq    $4, %rax
    jmp     .Lp4_j_vec
    
.Lp4_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp4_reduce
    
    movq    $0, %rax
.Lp4_j_scalar_loop:
    cmpq    %rcx, %rax
    jge     .Lp4_reduce
    
    leaq    (%rbx, %rax), %r8
    subq    %rcx, %r8
    
    movsd   (%rdx, %r8, 8), %xmm2
    movsd   (%r9, %r8, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    
    # Add to acc (ymm1). Add to lane 0.
    vextractf128 $0, %ymm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vinsertf128 $0, %xmm1, %ymm1, %ymm1
    
    addq    $1, %rax
    jmp     .Lp4_j_scalar_loop

.Lp4_reduce:
    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     # Low 128 bits: [d0+d2, d1+d3]
    # Now xmm1 has [d0+d2, d1+d3]
    # We need sum = (d0+d2) + (d1+d3)
    # Use shufpd or extract
    movhlps %xmm1, %xmm2            # xmm2 = d1+d3
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = sum
    
    # w[i] += alpha * sum
    vmulsd  %xmm0, %xmm1, %xmm1     # alpha * sum
    movsd   (%r8, %r11, 8), %xmm2    # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r8, %r11, 8)
    
    addq    $1, %r11
    jmp     .Lp4_i

.Lp4_done:
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
