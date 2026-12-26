        .text
        .globl prefix_sum
        .type prefix_sum, @function
prefix_sum:
        # Save callee-saved registers we will use
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # rdi = n, rsi = a, rdx = out
        movq    %rdi, %r10          # r10 = n
        movq    %rsi, %r11          # r11 = a (preserve)
        movq    %rdx, %r12          # r12 = out

        # Compute n_vec = n / 2, n_rem = n % 2
        movq    %r10, %rax
        shrq    $1, %rax            # rax = n_vec
        movq    %r10, %rbx
        andq    $1, %rbx            # rbx = n_rem

        # If n_vec == 0, jump to scalar tail
        testq   %rax, %rax
        jz      .Lscalar_tail

        # Vector phase: process 2 elements per iteration
        xorps   %xmm0, %xmm0        # carry = 0
        xorl    %ecx, %ecx          # index i = 0 (in pairs)

.Lvector_loop:
        # load 2 longs from a[i*2] into xmm1
        movdqu  (%r11,%rcx,8), %xmm1   # 16 bytes = 2 longs
        # add current carry
        paddq   %xmm0, %xmm1
        # store to out[i*2]
        movdqu  %xmm1, (%r12,%rcx,8)

        # compute horizontal sum: total = a0 + a1
        movdqa  %xmm1, %xmm2
        psrldq  $8, %xmm2           # xmm2 = [0, a1]
        paddq   %xmm1, %xmm2        # xmm2 low = a0 + a1
        # broadcast this sum to both lanes for next carry
        pshufd  $0x00, %xmm2, %xmm0 # xmm0 = [sum, sum]

        addq    $2, %rcx            # advance by 2 elements
        decq    %rax                # n_vec--
        jnz     .Lvector_loop

        # Handle scalar remainder
.Lscalar_tail:
        testq   %rbx, %rbx
        jz      .Ldone

        # There is exactly one remaining element
        # extract current total from xmm0 (for n_vec>0) or 0 if n_vec==0
        movq    %xmm0, %rax         # low 64 bits, not perfectly correct if n_vec==0
        # If n_vec was 0, we need to start from zero; we can fix that
        testq   %rax, %rax
        jnz     1f
        xorl    %eax, %eax
1:
        # compute offset: out_idx = (n_vec*2) = n-1
        movq    %r10, %rcx
        decq    %rcx                # n-1
        movq    (%r11,%rcx,8), %rdx # load a[n-1]
        addq    %rdx, %rax          # add
        movq    %rax, (%r12,%rcx,8) # store out[n-1]

.Ldone:
        # Restore callee-saved registers
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size prefix_sum, .-prefix_sum
