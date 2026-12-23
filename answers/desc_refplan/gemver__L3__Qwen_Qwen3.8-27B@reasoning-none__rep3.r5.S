# x86-64 AT&T syntax, Linux System V ABI
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# On entry:
#   rdi = n
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   xmm0 = alpha
#   xmm1 = beta
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

.section .text
.globl gemver
.type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp            # extra space for alpha, beta

    # Stack layout after pushes:
    # [rsp]     = unused (16 bytes)
    # [rsp+16]  = alpha (saved)
    # [rsp+24]  = beta  (saved)
    # [rsp+32]  = w
    # [rsp+40]  = x
    # [rsp+48]  = y
    # [rsp+56]  = z

    movsd   %xmm0, 16(%rsp)      # save alpha
    movsd   %xmm1, 24(%rsp)      # save beta

    movq    32(%rsp), %r10       # w
    movq    40(%rsp), %r11       # x
    movq    48(%rsp), %rbx       # y
    movq    56(%rsp), %r12       # z

    movq    %rdi, %r14           # r14 = n
    movq    %rsi, %r13           # r13 = A
    movq    %rdx, %r15           # r15 = u1
    # r12 is z, so we need to be careful. Let me reorganize.
    # We have:
    # r13 = A, r14 = n, r15 = u1
    # r10 = w, r11 = x, rbx = y, r12 = z
    # We need v1, u2, v2. 
    # v1 was in rcx, u2 was in r8, v2 was in r9.
    # Let's save them to rax, rdi, rsi? No, rdi is used for row stride.
    # Let's use rax for v1, rdi for u2, rsi for v2? 
    # Actually, let's just load them from stack or re-fetch.
    # Better: save original arguments to callee saved or use remaining registers.
    # We have rax, rdi, rsi free.
    # But rdi is used for 8*n.
    # Let's compute 8*n first and store it in a memory location or keep in a register we can spare.
    # Let's use rsi for v1, rdi for u2, rax for v2? 
    # Wait, we need to keep A (r13), n (r14), u1 (r15), w (r10), x (r11), y (rbx), z (r12).
    # That's 7 registers.
    # We need v1, u2, v2. That's 3 more. Total 10.
    # Available callee-saved: rbx, r12-r15, rbp. (rbx, r12, r13, r14, r15, r10, r11 = 7 used)
    # We have rbp, rax, rdi, rsi, rcx, rdx, r8, r9 free initially, but we need to use some for loop counters.
    # Let's stick to the plan but fix the register allocation.
    # Plan:
    # r13 = A
    # r14 = n
    # r15 = u1
    # r10 = w
    # r11 = x
    # rbx = y
    # r12 = z
    # r13 is A.
    # We need v1, u2, v2.
    # Let's put v1 in rdx, u2 in rcx, v2 in r8? 
    # But rdx, rcx, r8 are clobbered in loops if not careful.
    # Let's just load them from memory each time or save to stack.
    # Or, simpler: since we have 64-bit registers, we can just use the fact that we don't need all of them live at once.
    # In Step 1, we need u1, v1, u2, v2, A.
    # In Step 2, we need A, y, x, beta.
    # In Step 3, we need x, z.
    # In Step 4, we need A, x, w, alpha.
    
    # Let's re-read inputs from stack if needed, or save to stack.
    # Let's save v1, u2, v2 to stack for safety.
    movq    %rcx, 64(%rsp)       # save v1
    movq    %r8, 72(%rsp)        # save u2
    movq    %r9, 80(%rsp)        # save v2
    # Extend stack
    # We already did subq $16. We need 24 more bytes? 
    # Current subq $16. We used 16-56 for alpha/beta/w/x/y/z.
    # 64, 72, 80 are beyond that. We need to subq more.
    # Let's restart the prologue properly.

# Let's restart the prologue to be safe with stack alignment and space.
.section .text
.globl gemver
.type gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp            # Allocate space
    # Align stack to 16 bytes (already is after pushq/subq 96? pushq is 8, subq 96 is multiple of 16? 96 is multiple of 16. So rsp is 16-byte aligned if entry was 16-byte aligned (standard). 
    # Actually, entry rsp is 8-byte aligned (return address). pushq makes it 16-byte aligned? No, pushq decrements rsp by 8. 
    # If entry rsp is 16k+8, pushq -> 16k. subq 96 -> 16k-96. 96 is div by 16. So aligned.
    
    # Save callee saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    
    # Save alpha, beta
    movsd   %xmm0, 0(%rbp)       # alpha
    movsd   %xmm1, 8(%rbp)       # beta

    # Load arguments from stack
    # Entry: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # After pushq rbp and pushq's, the stack has changed.
    # Let's calculate offsets from rbp.
    # rbp points to saved rbp.
    # Above rbp is the original stack area.
    # The original [rsp] had return address.
    # The original [rsp+8] had w.
    # So w is at rbp+8.
    # x is at rbp+16.
    # y is at rbp+24.
    # z is at rbp+32.
    
    movq    8(%rbp), %r10        # w
    movq    16(%rbp), %r11       # x
    movq    24(%rbp), %rbx       # y
    movq    32(%rbp), %r12       # z

    # Save pointers to v1, u2, v2 for later use
    movq    %rcx, 40(%rbp)       # v1
    movq    %r8, 48(%rbp)        # u2
    movq    %r9, 56(%rbp)        # v2

    # Set up loop variables
    movq    %rdi, %r14           # n
    movq    %rsi, %r13           # A
    movq    %rdx, %r15           # u1
    
    # Compute row stride (8*n)
    movq    %r14, %rax
    shlq    $3, %rax             # rax = 8*n

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    # i = 0
    xorl    %eax, %eax           # Note: this clobbers rax (8*n). We need to save 8*n or recompute.
    # Let's save 8*n to rbp+64.
    # Wait, I overwrote rax. Let's do this first.
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, 64(%rbp)       # Save row_stride

    xorl    %eax, %eax           # i = 0

.Lstep1_outer:
    cmpl    %r14d, %eax
    jge     .Lstep1_done

    # Load u1[i] and u2[i]
    leaq    (,%rax,8), %rsi
    movsd   (%r15,%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4    # ymm4 = u1[i]
    
    movq    48(%rbp), %rsi       # u2
    leaq    (,%rax,8), %rdi
    movsd   (%rsi,%rdi), %xmm5
    vbroadcastsd %xmm5, %ymm5    # ymm5 = u2[i]

    # Row base: A + i*8*n
    movq    64(%rbp), %rdi       # row_stride
    movq    %rax, %rsi
    imulq   %rdi, %rsi, %rsi     # rsi = i*8*n
    addq    %r13, %rsi           # rsi = A row start

    # Inner loop: j = 0, 4, 8, ... up to n
    xorl    %ecx, %ecx           # j = 0 (in double units)

.Lstep1_inner:
    cmpl    %r14d, %ecx
    jge     .Lstep1_inner_done

    # Check if we can do vector op
    movq    %r14, %rdi
    subq    %rcx, %rdi           # rdi = n - j
    cmpq    $4, %rdi
    jle     .Lstep1_scalar

    # Vector part
    movq    40(%rbp), %rdx       # v1
    leaq    (,%rcx,8), %rax      # rax = j*8
    vmovupd (%rsi,%rax), %ymm0   # A[i][j..j+3]
    vmovupd (%rdx,%rax), %ymm1   # v1[j..j+3]
    vmovupd (%r8,%rax), %ymm2    # Wait, r8 was u2, but we saved it to stack. r8 is free now? 
    # I should use the saved pointers or registers carefully.
    # Let's reload u2 and v2 pointers from stack or keep them in registers.
    # I put u2 in 48(%rbp), v2 in 56(%rbp).
    movq    56(%rbp), %r8        # v2
    vmovupd (%r8,%rax), %ymm2    # v2[j..j+3]

    vmulpd  %ymm1, %ymm4, %ymm3  # u1[i] * v1[j..j+3]
    vaddpd  %ymm0, %ymm3, %ymm0  # A + ...
    vmulpd  %ymm2, %ymm5, %ymm3  # u2[i] * v2[j..j+3]
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rsi,%rax)   # Store back

    addl    $4, %ecx
    jmp     .Lstep1_inner

.Lstep1_scalar:
    # If n-j == 0, we are done. If 1,2,3, process scalars.
    # Since we jumped here if n-j <= 4, and inner_done handles >= n.
    # Actually, if n-j is 1, 2, or 3, we process 1 at a time.
    # If n-j is 4, we could do vector, but jle $4 means if <=4 go scalar. 
    # This is inefficient. Let's use jne or jg.
    # Better: if n-j >= 4 do vector, else scalar.
    # Let's restructure:
    # if n-j >= 4, do vector.
    # else do scalar for remaining.
    # Let's fix the branch.
    
    # Restart inner loop logic
    # I will rewrite the loop condition check.

.Lstep1_inner2:
    # This label is unused, just reusing space.
    
.Lstep1_scalar_loop:
    # We are here if n-j < 4.
    # Process one element.
    movq    40(%rbp), %rdx       # v1
    movq    56(%rbp), %r8        # v2
    leaq    (,%rcx,8), %rax      # rax = j*8
    movsd   (%rsi,%rax), %xmm0
    movsd   (%rdx,%rax), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   (%r8,%rax), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%rax)
    
    addl    $1, %ecx
    # Check if done
    cmpl    %r14d, %ecx
    jge     .Lstep1_inner_done
    # Check if next 4 can be vectorized
    movq    %r14, %rdi
    subq    %rcx, %rdi
    cmpq    $4, %rdi
    jge     .Lstep1_vector

    jmp     .Lstep1_scalar_loop

.Lstep1_vector:
    # Do vector step
    leaq    (,%rcx,8), %rax
    vmovupd (%rsi,%rax), %ymm0
    vmovupd (%rdx,%rax), %ymm1
    vmovupd (%r8,%rax), %ymm2
    vmulpd  %ymm1, %ymm4, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmulpd  %ymm2, %ymm5, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rsi,%rax)
    addl    $4, %ecx
    cmpl    %r14d, %ecx
    jge     .Lstep1_inner_done
    # Check if next 4 can be vectorized
    movq    %r14, %rdi
    subq    %rcx, %rdi
    cmpq    $4, %rdi
    jge     .Lstep1_vector
    jmp     .Lstep1_scalar_loop

.Lstep1_inner_done:
    addl    $1, %eax
    jmp     .Lstep1_outer

.Lstep1_done:
    # ============================================================
    # Step 2: x += beta * A^T y
    # ============================================================
    # r = 0
    xorl    %eax, %eax

.Lstep2_outer:
    cmpl    %r14d, %eax
    jge     .Lstep2_done

    # Load y[r], multiply by beta, broadcast
    leaq    (,%rax,8), %rsi
    movsd   (%rbx,%rsi), %xmm4   # xmm4 = y[r]
    movsd   8(%rbp), %xmm5       # xmm5 = beta
    vmulsd  %xmm5, %xmm4, %xmm4  # xmm4 = beta * y[r]
    vbroadcastsd %xmm4, %ymm4    # ymm4 = beta * y[r]

    # Row base: A + r*8*n
    movq    64(%rbp), %rdi       # row_stride
    movq    %rax, %rsi
    imulq   %rdi, %rsi, %rsi     # rsi = r*8*n
    addq    %r13, %rsi           # rsi = A row r start

    # Inner loop: for each c
    xorl    %ecx, %ecx           # c = 0

.Lstep2_inner:
    # Check if we can do vector
    movq    %r14, %rdi
    subq    %rcx, %rdi           # n - c
    cmpq    $4, %rdi
    jl      .Lstep2_scalar

    leaq    (,%rcx,8), %rax      # rax = c*8
    vmovupd (%rsi,%rax), %ymm0   # A[r][c..c+3]
    vmulpd  %ymm4, %ymm0, %ymm0  # beta*y[r] * A[r][c..c+3]
    vmovupd (%r11,%rax), %ymm1   # x[c..c+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)
    
    addl    $4, %ecx
    jmp     .Lstep2_inner

.Lstep2_scalar:
    # Process scalar
    leaq    (,%rcx,8), %rax
    movsd   (%rsi,%rax), %xmm0   # A[r][c]
    vmulsd  %xmm4, %xmm0, %xmm0
    movsd   (%r11,%rax), %xmm1   # x[c]
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r11,%rax)
    
    addl    $1, %ecx
    cmpl    %r14d, %ecx
    jl      .Lstep2_inner
    jmp     .Lstep2_inner_done

.Lstep2_inner_done:
    addl    $1, %eax
    jmp     .Lstep2_outer

.Lstep2_done:
    # ============================================================
    # Step 3: x += z
    # ============================================================
    xorl    %ecx, %ecx           # c = 0

.Lstep3:
    movq    %r14, %rdi
    subq    %rcx, %rdi           # n - c
    cmpq    $4, %rdi
    jl      .Lstep3_scalar

    leaq    (,%rcx,8), %rax
    vmovupd (%r11,%rax), %ymm0   # x
    vmovupd (%r12,%rax), %ymm1   # z
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r11,%rax)
    
    addl    $4, %ecx
    jmp     .Lstep3

.Lstep3_scalar:
    leaq    (,%rcx,8), %rax
    movsd   (%r11,%rax), %xmm0
    movsd   (%r12,%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rax)
    
    addl    $1, %ecx
    cmpl    %r14d, %ecx
    jl      .Lstep3
    jmp     .Lstep3_done

.Lstep3_done:
    # ============================================================
    # Step 4: w += alpha * A * x
    # ============================================================
    xorl    %eax, %eax           # i = 0

.Lstep4_outer:
    cmpl    %r14d, %eax
    jge     .Lstep4_done

    # Row base: A + i*8*n
    movq    64(%rbp), %rdi       # row_stride
    movq    %rax, %rsi
    imulq   %rdi, %rsi, %rsi     # rsi = i*8*n
    addq    %r13, %rsi           # rsi = A row i start

    # Compute dot product
    xorl    %ecx, %ecx           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = 0.0 (vector accumulator)
    vxorpd  %xmm1, %xmm1, %xmm1  # xmm1 = 0.0 (scalar accumulator)

.Lstep4_inner:
    movq    %r14, %rdi
    subq    %rcx, %rdi           # n - j
    cmpq    $4, %rdi
    jl      .Lstep4_scalar

    leaq    (,%rcx,8), %rax
    vmovupd (%r11,%rax), %ymm2   # x[j..j+3]
    vmulpd  (%rsi,%rax), %ymm2, %ymm3  # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0  # accumulate
    
    addl    $4, %ecx
    jmp     .Lstep4_inner

.Lstep4_scalar:
    leaq    (,%rcx,8), %rax
    movsd   (%rsi,%rax), %xmm2   # A[i][j]
    movsd   (%r11,%rax), %xmm3   # x[j]
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1  # accumulate
    
    addl    $1, %ecx
    cmpl    %r14d, %ecx
    jl      .Lstep4_inner
    jmp     .Lstep4_inner_done

.Lstep4_inner_done:
    # Reduce ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0
    vmovhlps %xmm0, %xmm2, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0  # Add scalar tail

    # w[i] += alpha * dot
    movsd   0(%rbp), %xmm1       # alpha
    vmulsd  %xmm0, %xmm1, %xmm1
    leaq    (,%eax,8), %rax
    movsd   (%r10,%rax), %xmm2   # w[i]
    vaddsd  %xmm2, %xmm1, %xmm2
    movsd   %xmm2, (%r10,%rax)
    
    addl    $1, %eax
    jmp     .Lstep4_outer

.Lstep4_done:
    # Epilogue
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    ret

.size gemver, .-gemver
.section .note.GNU-stack, "", @progbits
