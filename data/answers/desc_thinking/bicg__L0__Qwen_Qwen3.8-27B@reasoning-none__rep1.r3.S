    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V AMD64 calling convention:
    #   %rdi = m
    #   %rsi = n
    #   %rdx = A (const double *)
    #   %rcx = s (double *)
    #   %r8  = q (double *)
    #   %r9  = p (const double *)
    #   stack [%rsp+8] = r (const double *)
    #
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes), the 7th argument is at %rsp+48
    # But wait: push rbp (rsp-=8), push rbx (rsp-=8), push r12 (rsp-=8),
    # push r13 (rsp-=8), push r14 (rsp-=8), push r15 (rsp-=8)
    # So 6 pushes = 48 bytes. The 7th arg was at original %rsp+8, now at %rsp+48+8 = %rsp+56? 
    # Let's be careful.
    # Before pushes: stack layout:
    #   [%rsp+0] = return address
    #   [%rsp+8] = r (7th arg)
    # After 6 pushes, %rsp is decreased by 48.
    # So r is now at %rsp + 8 + 48 = %rsp + 56? No.
    # Let's trace: 
    #   Original %rsp = S
    #   [%rsp+0] = return addr
    #   [%rsp+8] = r
    #   After push %rbp: %rsp = S-8
    #   After push %rbx: %rsp = S-16
    #   After push %r12: %rsp = S-24
    #   After push %r13: %rsp = S-32
    #   After push %r14: %rsp = S-40
    #   After push %r15: %rsp = S-48
    #   So r is at S+8 = %rsp + 48 + 8 = %rsp + 56.

    # Save arguments to callee-saved and usable registers
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbx        # rbx = q
    movq    %r9,  %rbp        # rbp = p
    movq    56(%rsp), %rsi    # rsi = r pointer

    # Phase 1: Zero out s[0..m-1]
    xorq    %rcx, %rcx        # counter = 0
zero_loop:
    cmpq    %rcx, %r12        # compare counter with m
    je      zero_done
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)   # s[counter] = 0.0
    incq    %rcx
    jmp     zero_loop
zero_done:

    # Phase 2: Main loop over i = 0..n-1
    xorq    %rcx, %rcx        # i = 0
outer_loop:
    cmpq    %rcx, %r13        # compare i with n
    je      outer_done

    # r_i = r[i]
    movsd   (%rsi,%rcx,8), %xmm0   # xmm0 = r[i]

    # Compute base address of row i in A: A + i*m*8
    movq    %rcx, %rax
    imulq   %r12, %rax          # rax = i * m
    leaq    (%r14,%rax,8), %rax # rax = &A[i*m]

    # q_i accumulator
    xorpd   %xmm1, %xmm1        # xmm1 = 0.0 (accumulator for q[i])

    # Inner loop over j = 0..m-1
    xorq    %rdx, %rdx          # j = 0
inner_loop:
    cmpq    %rdx, %r12          # compare j with m
    je      inner_done

    # Load A[i*m + j]
    movsd   (%rax,%rdx,8), %xmm2    # xmm2 = A[i*m+j]

    # s[j] += r_i * A[i*m+j]
    movsd   (%r15,%rdx,8), %xmm3    # xmm3 = s[j]
    movsd   %xmm0, %xmm4            # xmm4 = r_i (copy to avoid clobbering xmm0)
    mulsd   %xmm2, %xmm4            # xmm4 = r_i * A
    addsd   %xmm4, %xmm3            # xmm3 = s[j] + r_i*A
    movsd   %xmm3, (%r15,%rdx,8)   # s[j] = xmm3

    # q_i += A[i*m+j] * p[j]
    movsd   (%rbp,%rdx,8), %xmm5    # xmm5 = p[j]
    mulsd   %xmm5, %xmm2            # xmm2 = A * p[j]
    addsd   %xmm2, %xmm1            # xmm1 = q_i + A*p[j]

    incq    %rdx
    jmp     inner_loop
inner_done:

    # Store q[i]
    movsd   %xmm1, (%rbx,%rcx,8)

    incq    %rcx
    jmp     outer_loop
outer_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
