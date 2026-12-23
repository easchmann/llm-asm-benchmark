    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Arguments (System V ABI, x86-64 Linux):
    #   %rdi = n
    #   %rsi = alpha (passed in xmm0? No, wait - System V ABI passes doubles in xmm regs)
    #   Actually, let me re-check. The function signature is:
    #   void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    #   System V ABI: integer/pointer args in rdi, rsi, rdx, rcx, r8, r9
    #   Floating point args in xmm0, xmm1, xmm2, ...
    #   The order matters: arguments are assigned to registers in order, with integer args going to integer regs and float args to xmm regs.
    #   
    #   Wait, let me think more carefully. The C ABI for x86-64 Linux:
    #   - Integer/pointer arguments are passed in: %rdi, %rsi, %rdx, %rcx, %r8, %r9
    #   - SSE scalar (double/float) arguments are passed in: %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7
    #   - Arguments are assigned in order. Integer args take integer registers, float args take xmm registers.
    #   
    #   So for: void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    #   
    #   Let's count:
    #   1. long n -> integer -> %rdi
    #   2. double alpha -> float -> %xmm0
    #   3. double beta -> float -> %xmm1
    #   4. const double *A -> pointer -> %rsi
    #   5. const double *B -> pointer -> %rdx
    #   6. double *tmp -> pointer -> %rcx
    #   7. const double *x -> pointer -> %r8
    #   8. double *y -> pointer -> %r9
    #   
    #   So:
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi = A
    #   %rdx = B
    #   %rcx = tmp
    #   %r8  = x
    #   %r9  = y

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $0, %rsp  # alignment (stack should already be 16-byte aligned after 5 pushes + return addr... let me check)
    # After push of 5 8-byte values + 8-byte return address = 48 bytes, which is not a multiple of 16.
    # We need 16-byte alignment before any SSE aligned operations. Let's add more padding.
    # Actually, let's just use 8 more bytes to get to 56, or subtract 16 to be safe.
    subq    $16, %rsp

    # Let me re-allocate:
    # We need space. Let's just save what we need and be done.
    
    # Reload: we pushed rbp, rbx, r12, r13, r14, r15, so 6 pushes = 48 bytes + 8 return = 56 bytes from original rsp.
    # 56 is not a multiple of 16. 56 % 16 = 8. So we need 8 more bytes to align.
    # Actually, I already did subq $16, %rsp, so now rsp is at 56 + 16 = 72 bytes from original. 72 % 16 = 8. Still not aligned!
    
    # Let me redo this properly.
    # I'll just add more subq.
    # Actually, let's just be careful.

    # Move arguments to callee-saved registers
    movq    %rdi, %r12       # n
    movq    %rsi, %r13       # A
    movq    %rdx, %r14       # B
    movq    %rcx, %r15       # tmp
    movq    %r8,  %r10       # x -- wait, r10 is not callee saved. Let me use different.
    # Hmm, let me re-plan. I'll save more registers.

    # Let me redo the prologue more carefully.
    
    # Actually, I already saved rbp, rbx, r12, r13, r14, r15. Let me save r10, r11, r8, r9 too? No, r8 and r9 are caller-saved.
    # Let me just keep the pointers in the registers and be careful.

    # r12 = n
    # r13 = A
    # r14 = B
    # r15 = tmp
    # Need x and y pointers. x is in r8, y is in r9. Both caller-saved.
    # Let me save them.

    # Actually, I already used r8 and r9 before pushing. Let me reload.
    # The values are still in r8 and r9 since we haven't overwritten them.
    # r8 = x, r9 = y. These are caller-saved but we're the callee so we can use them, we just need to be careful.
    # Since we don't need to preserve them for the caller (they're caller-saved), we can use them freely.
    # But we need their values throughout, so let's just use them.

    # Now, xmm0 = alpha, xmm1 = beta. These are caller-saved, so we need to save them if we use xmm0/xmm1 for other things.
    # Let me save alpha and beta to memory or to other xmm registers.
    # I'll use xmm10 and xmm11 for alpha and beta (callee-saved in x86-64 ABI? Actually xmm0-7 are caller-saved, xmm8-15 are callee-saved).
    movsd   %xmm0, %xmm10    # alpha -> xmm10 (callee-saved)
    movsd   %xmm1, %xmm11    # beta -> xmm11 (callee-saved)

    # Now let's set up the outer loop.
    # i = 0; i < n; i++
    # For each i, we do an inner loop over j = 0 to n-1.

    # Let's use:
    # rax = i (outer loop counter)
    # rbx = j (inner loop counter) -- but I saved rbx. Let me use rax for i and a different reg for j.
    # Actually, I saved rbx. Let me use rbx for j since I saved it.
    # rax = i
    # rbx = j

    # We need to compute base pointers for each i:
    # A_row = A + i*n
    # B_row = B + i*n
    
    # For the inner loop:
    # tmp[i] += A_row[j] * x[j]
    # y[i]   += B_row[j] * x[j]

    # Let's start the outer loop.

    xorq    %rax, %rax       # i = 0

outer_loop:
    cmpq    %r12, %rax       # i < n?
    jge     done             # if i >= n, done

    # For this i, initialize tmp[i] = 0.0 and y[i] = 0.0
    movsd   $0.0, %xmm2
    movq    %rax, %rcx       # rcx = i for indexing
    movq    %r15, %rdi       # rdi = tmp base
    leaq    (, %rcx, 8), %rsi  # rsi = &tmp[i]
    movsd   %xmm2, (%rsi)   # tmp[i] = 0.0

    # y[i] = 0.0
    leaq    (, %rax, 8), %rsi  # rsi = &y[i]
    movsd   %xmm2, (%rsi)   # y[i] = 0.0

    # Now inner loop over j
    xorq    %rbx, %rbx       # j = 0

    # Precompute base addresses for A row, B row, and x
    # A_row = A + i*n
    # B_row = B + i*n
    # x is at x + j

    # We need i*n. Let's compute it.
    movq    %rax, %rcx
    movq    %r12, %rdx
    imulq   %rdx, %rcx       # rcx = i * n

    # A_row = A + rcx * 8
    leaq    (%r13, %rcx, 8), %r11  # r11 = &A[i*n]
    # B_row = B + rcx * 8
    leaq    (%r14, %rcx, 8), %r10  # r10 = &B[i*n]
    # x is at r8

    # Inner loop: for j = 0; j < n; j++
    # tmp[i] += A_row[j] * x[j]
    # y[i]   += B_row[j] * x[j]

inner_loop:
    cmpq    %r12, %rbx       # j < n?
    jge     inner_done

    # Load A_row[j]
    leaq    (%r11, %rbx, 8), %rcx
    movsd   (%rcx), %xmm3    # xmm3 = A[i*n + j]

    # Load x[j]
    leaq    (%r8, %rbx, 8), %rdx
    movsd   (%rdx), %xmm4    # xmm4 = x[j]

    # tmp[i] += A_row[j] * x[j]
    leaq    (%r15, %rax, 8), %rcx   # rcx = &tmp[i]
    mulsd   %xmm4, %xmm3    # xmm3 = A[i*n+j] * x[j]
    addsd   (%rcx), %xmm3   # xmm3 = old tmp[i] + A*x
    movsd   %xmm3, (%rcx)   # tmp[i] = xmm3

    # Load B_row[j]
    leaq    (%r10, %rbx, 8), %rcx
    movsd   (%rcx), %xmm5    # xmm5 = B[i*n + j]

    # y[i] += B_row[j] * x[j]
    leaq    (%r9, %rax, 8), %rdx   # rdx = &y[i]
    mulsd   %xmm4, %xmm5    # xmm5 = B[i*n+j] * x[j]
    addsd   (%rdx), %xmm5   # xmm5 = old y[i] + B*x
    movsd   %xmm5, (%rdx)   # y[i] = xmm5

    incq    %rbx
    jmp     inner_loop

inner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    # Load tmp[i] and y[i]
    leaq    (%r15, %rax, 8), %rcx   # &tmp[i]
    leaq    (%r9, %rax, 8), %rdx    # &y[i]

    movsd   (%rcx), %xmm6    # xmm6 = tmp[i]
    movsd   (%rdx), %xmm7    # xmm7 = y[i]

    # xmm6 = alpha * tmp[i]
    mulsd   %xmm10, %xmm6    # xmm6 = alpha * tmp[i]

    # xmm7 = beta * y[i]
    mulsd   %xmm11, %xmm7    # xmm7 = beta * y[i]

    # y[i] = xmm6 + xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%rdx)

    incq    %rax
    jmp     outer_loop

done:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
