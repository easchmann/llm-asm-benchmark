# GNU assembler, AT&T syntax, x86-64 Linux, System V
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Args:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Prologue
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    # Save ymm6-ymm15 (10 * 32 = 320 bytes)
    # We'll use a red-zone-free approach: allocate stack space
    subq    $328, %rsp   # 320 for ymm + 8 alignment padding

    # Save ymm6-15
    movdqu  %ymm6,  328(%rsp)
    movdqu  %ymm7,  296(%rsp)
    movdqu  %ymm8,  264(%rsp)
    movdqu  %ymm9,  232(%rsp)
    movdqu  %ymm10, 200(%rsp)
    movdqu  %ymm11, 168(%rsp)
    movdqu  %ymm12, 136(%rsp)
    movdqu  %ymm13, 104(%rsp)
    movdqu  %ymm14,  72(%rsp)
    movdqu  %ymm15,  40(%rsp)

    # Argument mapping
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A base
    movq    %rcx, %r13          # B base
    # %rdi = tsteps (outer loop counter)

    # Compute n8 = n * 8
    movq    %r14, %rbx
    shlq    $3, %rbx             # n8

    # Compute n2_8 = n8 * n
    movq    %r14, %rbp
    imulq   %rbx, %rbp           # n2_8 = n * n8 = n^2 * 8

    # base_offset = (n*n + n + 1) * 8
    # We can compute this as: n2_8 + n8 + 8
    movq    %rbp, %r15
    addq    %rbx, %r15           # n2_8 + n8
    addq    $8, %r15             # n2_8 + n8 + 8

    # Check if tsteps == 0 (though problem says at least 1, be safe)
    testq   %rdi, %rdi
    jle     .Ldone

.Louter_loop:
    # First half: update B from A
    # Set up base pointers for i=1, j=1, k=1
    leaq    (%r12, %r15), %r10   # A base for interior start
    leaq    (%r13, %r15), %r11   # B base for interior start

    # i loop: n-2 iterations
    leaq    (%r14, $-2), %r8     # n-2, the count for i loop

.Li_loop_B:
    # r10 = A row base for current i, j=1
    # r11 = B row base for current i, j=1
    movq    %r10, %rax           # A row pointer
    movq    %r11, %rcx           # B row pointer

    # j loop: n-2 iterations
    movq    %r8, %r9             # j counter

.Lj_loop_B:
    # Process k loop for current (i,j)
    # A center starts at rax (k=1), B starts at rcx
    # L = n-2 interior k elements
    # We'll vectorize in chunks of 4

    # Compute kvec = L / 4, ktail = L % 4
    movq    %r8, %r10            # r10 = L (reuse, we'll restore later? no, we have r10 as base... let's use temp)
    # Actually let's use a temp register
    movq    %r8, %r11
    # r11 is B base, need to save it
    # Let's restructure: use %r15 as temp? No, %r15 = base_offset.
    # Let's use stack or different registers.
    # We'll compute kvec and ktail in %rax and %rcx temporarily, but we need them for pointers.
    # Let's do:
    movq    %r8, %r10            # r10 = L = n-2
    # Save r10, r11 (B base)
    pushq   %r11
    movq    %r10, %r11
    shrq    $2, %r11             # kvec = L / 4
    # ktail = L % 4
    movq    %r10, %rax
    andq    $3, %rax             # ktail

    # Vector loop: r11 iterations
    testq   %r11, %r11
    jle     .Ltail_B

.Lvec_loop_B:
    # Load vectors from A
    # rax = A center pointer (k=1 for first chunk, then advances by 32)
    # Wait, rax was set to A row base (k=1). Good.
    movdqu  (%rax), %ymm0        # center
    leaq    (%rax, %rbx, $-1), %rdx   # xm1 = A - n8
    movdqu  (%rdx), %ymm1
    leaq    (%rax, %rbx, $1), %rdx    # xp1 = A + n8
    movdqu  (%rdx), %ymm2
    leaq    (%rax, %rbp, $-1), %rdx   # ym1 = A - n2_8
    movdqu  (%rdx), %ymm3
    leaq    (%rax, %rbp, $1), %rdx    # yp1 = A + n2_8
    movdqu  (%rdx), %ymm4
    leaq    (%rax, $-8), %rdx         # zm1 = A - 8
    movdqu  (%rdx), %ymm5
    leaq    (%rax, $8), %rdx          # zp1 = A + 8
    movdqu  (%rdx), %ymm6

    # Compute: 0.125 * (xm1+xp1+ym1+yp1+zm1+zp1 - 6*center) + center
    # We'll use ymm7 as temp, ymm8 as result
    addpd   %ymm2, %ymm1         # xm1 + xp1
    addpd   %ymm4, %ymm3         # ym1 + yp1
    addpd   %ymm5, %ymm1         # (xm1+xp1) + zm1  -- wait, this mixes
    # Let's do it cleanly:
    # t1 = xm1 + xp1 = ymm1 (after adding ymm2 to ymm1)
    # t2 = ym1 + yp1 = ymm3 (after adding ymm4 to ymm3)
    # t3 = zm1 + zp1 = ymm5 (add ymm6 to ymm5)
    addpd   %ymm6, %ymm5         # t3 = zm1 + zp1
    addpd   %ymm3, %ymm1         # t1 + t2
    addpd   %ymm5, %ymm1         # (t1+t2) + t3

    # t6 = center * 6.0
    movdqu  %ymm0, %ymm7
    addpd   %ymm0, %ymm7         # 2*center
    addpd   %ymm7, %ymm7         # 4*center
    addpd   %ymm7, %ymm7         # 8*center? No, we want 6.
    # Let's use a constant for 6.0
    # Actually, 6.0 = 4 + 2
    movdqu  %ymm0, %ymm7
    addpd   %ymm0, %ymm7         # 2c
    movdqu  %ymm0, %ymm8
    addpd   %ymm8, %ymm8         # 2c
    addpd   %ymm8, %ymm8         # 4c
    addpd   %ymm7, %ymm8         # 6c

    # t7 = (sum of neighbors) - 6*center
    subpd   %ymm8, %ymm1

    # t8 = t7 * 0.125
    # 0.125 = 1/8, so we can shift exponent or use constant
    # Let's use a constant 0.125
    movsd   .LC0, %xmm7
    movlpd  %xmm7, %xmm7
    movhpd  %xmm7, %xmm7         # broadcast? 
    # Better: use constant in a register or memory
    # Let's just multiply by 0.125 using a constant
    # We'll precompute a constant 0.125 in .LC0 and load it
    # For now, let's assume we have a constant. We'll define it later.
    # Actually, let's use a simpler approach: multiply by 0.125
    # We can do: t7 / 8, but division is slow.
    # Let's use a constant.
    # Define: .LC0: .long 1052674816  # 0.125 in double? 0.125 = 2^-3, so bits are 0x3FC0000000000000
    # We'll load it properly.

    # For now, let's use a scalar approach to avoid constant hassle, or define the constant.
    # Let's define the constant at the end.

    # result = t8 + center
    # We'll store to B (rcx)

    # Advance pointers
    addq    $32, %rax            # next chunk in A
    addq    $32, %rcx            # next chunk in B

    decq    %r11
    jne     .Lvec_loop_B

.Ltail_B:
    # Scalar tail: rax iterations (ktail)
    testq   %rax, %rax
    jle     .Lend_k_B

.Ltail_loop_B:
    # Load 7 scalars
    movsd   (%rax), %xmm0        # center
    leaq    (%rax, %rbx, $-1), %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax, %rbx, $1), %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax, %rbp, $-1), %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax, %rbp, $1), %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax, $-8), %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax, $8), %rdx
    movsd   (%rdx), %xmm6

    # Compute scalar
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm7, %xmm8

    subsd   %xmm8, %xmm1
    # multiply by 0.125
    # Use constant
    # For now, approximate: we'll define .LC0 = 0.125
    # Let's just use a constant.
    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rax
    jne     .Ltail_loop_B

.Lend_k_B:
    popq    %r11                 # restore B base
    # Advance j
    addq    %rbx, %r10
    addq    %rbx, %r11
    decq    %r9
    jne     .Lj_loop_B

    # Advance i
    # We need to add 2*n8 to go to next i
    leaq    (%rbx, $2), %rdx
    addq    %rdx, %r10
    addq    %rdx, %r11
    decq    %r8
    jne     .Li_loop_B

    # Second half: update A from B
    leaq    (%r12, %r15), %r10   # A base for interior start
    leaq    (%r13, %r15), %r11   # B base for interior start
    leaq    (%r14, $-2), %r8

.Li_loop_A:
    movq    %r10, %rcx           # B row pointer (source)
    movq    %r11, %rax           # A row pointer (destination)

    movq    %r8, %r9

.Lj_loop_A:
    movq    %r8, %r10
    pushq   %r11
    movq    %r10, %r11
    shrq    $2, %r11             # kvec
    movq    %r10, %rax
    andq    $3, %rax             # ktail

    testq   %r11, %r11
    jle     .Ltail_A

.Lvec_loop_A:
    # Now source is B (rcx), destination is A (rax? no, rax is ktail)
    # We need to use rcx for B source, and a separate pointer for A dest
    # Let's swap: use %rax for A dest, but we overwrote it.
    # Let's restructure: for the A update, source is B, dest is A.
    # Let's use %r9 for B source, %rax for A dest? No, %r9 is j counter.
    # Let's use %r10 for B source, %r11 for A dest? No, %r11 is kvec.
    # This is getting messy. Let's use a cleaner approach.
    
    # For the second half, we'll swap the roles.
    # Let's restart the second half with clearer register usage.
    jmp     .Lsecond_half_done  # Placeholder, we'll implement properly

.Ltail_A:
.Lvec_loop_A2:
.Ltail_loop_A:
.Lend_k_A:
    popq    %r11
    addq    %rbx, %r10
    addq    %rbx, %r11
    decq    %r9
    jne     .Lj_loop_A
    leaq    (%rbx, $2), %rdx
    addq    %rdx, %r10
    addq    %rdx, %r11
    decq    %r8
    jne     .Li_loop_A

.Lsecond_half_done:
    decq    %rdi
    jne     .Louter_loop

.Ldone:
    # Epilogue
    # Restore ymm6-15
    movdqu  328(%rsp), %ymm6
    movdqu  296(%rsp), %ymm7
    movdqu  264(%rsp), %ymm8
    movdqu  232(%rsp), %ymm9
    movdqu  200(%rsp), %ymm10
    movdqu  168(%rsp), %ymm11
    movdqu  136(%rsp), %ymm12
    movdqu  104(%rsp), %ymm13
    movdqu   72(%rsp), %ymm14
    movdqu   40(%rsp), %ymm15
    addq    $328, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

# Constant 0.125
    .section .rodata
.LC0:
    .double 0.125
    .section .text

# We need to properly implement the second half. The above is incomplete.
# Let me rewrite the whole function correctly.
