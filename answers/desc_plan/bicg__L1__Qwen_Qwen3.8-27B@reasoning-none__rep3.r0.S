# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
#
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# %rdi = m
# %rsi = n
# %rdx = A
# %rcx = s
# %r8  = q
# %r9  = p
# [rsp+8] = r

    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load r pointer from stack (6th argument)
    # After pushes, r is at original rsp + 8, which is now rbp + 8 + 5*8 + 8 = rbp + 56?
    # Let's be careful.
    # Original rsp points to r.
    # We did:
    # push rbp  (rsp -= 8, [rsp] = rbp)
    # push rbx  (rsp -= 8, [rsp] = rbx)
    # push r12  (rsp -= 8, [rsp] = r12)
    # push r13  (rsp -= 8, [rsp] = r13)
    # push r14  (rsp -= 8, [rsp] = r14)
    # push r15  (rsp -= 8, [rsp] = r15)
    # So original rsp is at rsp + 48.
    # r is at original rsp + 8 = rsp + 56.
    movq    56(%rbp), %r10   # r10 = r pointer

    # Save m and n to callee-saved registers for easy access
    movq    %rdi, %r13       # r13 = m
    movq    %rsi, %r14       # r14 = n

    # Zero out s[0..m-1]
    # s is in %rcx
    # We'll use AVX-256 to zero 4 doubles at a time.
    movq    %r13, %rax
    shrq    $2, %rax         # rax = m / 4
    movq    %rcx, %rbx       # rbx = current pointer into s

    # Preload zero vector
    vzeroupper
    vxorpd  %ymm0, %ymm0
    je      .Lzero_done
    .Lzero_loop:
        vmovapd %ymm0, (%rbx)
        addq    $32, %rbx
        decq    %rax
        jne     .Lzero_loop
    .Lzero_done:

    # Handle remaining m % 4 elements
    movq    %r13, %rax
    andq    $3, %rax         # rax = m % 4
    .Lzero_tail:
        testq   %rax, %rax
        je      .Lzero_tail_done
        movsd   $0.0, (%rbx)
        addq    $8, %rbx
        decq    %rax
        jmp     .Lzero_tail
    .Lzero_tail_done:

    # Now setup outer loop pointers
    # A is in %rdx
    # s is in %rcx
    # q is in %r8
    # p is in %r9
    # r is in %r10
    # n is in %r14
    # m is in %r13

    # r12 = A row pointer (starts at A)
    movq    %rdx, %r12
    # r15 = q pointer (starts at q)
    movq    %r8,  %r15
    # Outer loop counter
    xorq    %rax, %rax       # rax = i

    .Louter_loop:
        cmpq    %r14, %rax
        jge     .Louter_done

        # Load r[i] into xmm0, broadcast to ymm0
        leaq    (%r10, %rax, 8), %rcx_temp  # Wait, can't use rcx_temp like that.
        # Let's use a different approach.
        movq    %r10, %rsi
        movq    %rax, %rdx_temp
        # Actually, let's just compute the address.
        # We need r[i] where i is in rax.
        # Address = r10 + rax * 8
        leaq    (%r10, %rax, 8), %rsp_temp  # Can't use rsp.
        # Let's use rbx since we don't need it here.
        movq    %r10, %rbx
        leaq    (%rbx, %rax, 8), %rbx
        movsd   (%rbx), %xmm0
        vbroadcastsd %xmm0, %ymm0   # ymm0 = r[i] broadcast

        # Initialize dot product accumulator
        vxorpd  %ymm1, %ymm1

        # Initialize tail dot product accumulator
        vxorpd  %xmm5, %xmm5

        # Setup inner loop pointers
        # A row pointer is in r12
        # p pointer: need to reset to p each time
        movq    %r9,  %r13_temp   # can't use r13_temp
        # Let's use r13 for p pointer, but r13 holds m.
        # Let's use rbx for p pointer.
        movq    %r9,  %rbx        # rbx = p pointer
        # s pointer: need to reset to s each time
        # s is in %rcx originally, but we used rcx for r[i] address calc? No, we used rbx.
        # Wait, %rcx is the s pointer from arguments. We haven't modified it?
        # In the zeroing loop, we used %rbx as the pointer, so %rcx is still s.
        # Let's use %rcx for s pointer.
        # But wait, we just did `movq %r10, %rbx` and `leaq (%rbx, %rax, 8), %rbx`.
        # So %rcx is still the original s pointer. Good.
        # Let's use %rcx for s pointer in the inner loop.

        # Compute m_vec = m / 4
        movq    %r13, %rsi
        shrq    $2, %rsi         # rsi = m / 4

        # Inner vectorized loop
        testq   %rsi, %rsi
        jle     .Linner_vec_done

        .Linner_vec_loop:
            # Load A[i][j..j+3]
            vmovapd (%r12), %ymm2
            # Load p[j..j+3]
            vmovapd (%rbx), %ymm3
            # dot += A * p
            vmulpd  %ymm3, %ymm2   # ymm2 = A * p
            vaddpd  %ymm2, %ymm1   # ymm1 += A * p
            # s += r_i * A
            vmulpd  %ymm0, %ymm2   # ymm2 = r_i * A
            vmovapd (%rcx), %ymm4
            vaddpd  %ymm2, %ymm4   # ymm4 = s + r_i * A
            vmovapd %ymm4, (%rcx)  # store s

            # Advance pointers
            addq    $32, %r12
            addq    $32, %rbx
            addq    $32, %rcx

            decq    %rsi
            jne     .Linner_vec_loop
        .Linner_vec_done:

        # Handle tail (m % 4 elements)
        movq    %r13, %rsi
        andq    $3, %rsi         # rsi = m % 4
        testq   %rsi, %rsi
        jle     .Linner_tail_done

        .Linner_tail_loop:
            # Load A[i][j]
            movsd   (%r12), %xmm2
            # Load p[j]
            movsd   (%rbx), %xmm3
            # dot += A * p
            mulsd   %xmm3, %xmm2
            addsd   %xmm2, %xmm5
            # s += r_i * A
            mulsd   %xmm0, %xmm2   # xmm2 = r_i * A
            movsd   (%rcx), %xmm4
            addsd   %xmm2, %xmm4
            movsd   %xmm4, (%rcx)

            # Advance pointers
            addq    $8, %r12
            addq    $8, %rbx
            addq    $8, %rcx

            decq    %rsi
            jne     .Linner_tail_loop
        .Linner_tail_done:

        # Reduce ymm1 (4 doubles) to scalar
        # ymm1 has [a0, a1, a2, a3]
        # Extract high 128 bits
        vextractf128 $1, %ymm1, %xmm6
        # Add low and high 128-bit halves
        vaddpd  %xmm6, %xmm1
        # Now xmm1 has [a0+a2, a1+a3]
        # Extract high 64 bits of xmm1
        movhlps %xmm1, %xmm6
        # Add
        addsd   %xmm6, %xmm1
        # Now xmm1 has the sum of the 4 doubles
        # Add tail dot product
        addsd   %xmm5, %xmm1

        # Store q[i]
        movsd   %xmm1, (%r15)

        # Advance outer loop pointers
        # A row pointer: add m * 8
        movq    %r13, %rsi
        salq    $3, %rsi
        addq    %rsi, %r12
        # q pointer: add 8
        addq    $8, %r15

        # i++
        incq    %rax
        jmp     .Louter_loop

    .Louter_done:

    vzeroupper

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
