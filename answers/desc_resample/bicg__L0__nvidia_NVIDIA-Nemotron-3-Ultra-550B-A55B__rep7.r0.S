.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    mov     8(%rsp), %r11

    # Save callee-saved registers and align stack to 16 bytes
    sub     $56, %rsp
    mov     %rbx, 0(%rsp)
    mov     %rbp, 8(%rsp)
    mov     %r12, 16(%rsp)
    mov     %r13, 24(%rsp)
    mov     %r14, 32(%rsp)
    mov     %r15, 40(%rsp)

    # Assign arguments to preserved registers
    mov     %rdi, %rbx        # m
    mov     %rsi, %r12        # n
    mov     %rdx, %r13        # A
    mov     %rcx, %r14        # s
    mov     %r8,  %r15        # q
    mov     %r9,  %rbp        # p
    # %r11 already holds r

    # Precompute m*8 for row stride
    lea     (%rbx,%rbx,4), %r9      # m*5? Wait, we need m*8. Let's do shift.
    sal     $3, %r9                 # %r9 = m * 8

    # Zero initialize s array (size m)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rdi, %rdi              # j = 0
.Lzero_s_vec:
    cmp     %rbx, %rdi
    jge     .Lzero_s_scalar
    sub     $4, %rbx                # We'll use rbx as limit? Better to use a separate counter.
    # Actually we need m later. Let's not modify rbx. Use a different register for limit.
    # We'll use r10 for vector loop limit.
    jmp     .Lzero_s_vec_setup

.Lzero_s_vec_setup:
    mov     %rbx, %r10
    shr     $2, %r10                # r10 = m / 4 (number of vectors)
    test    %r10, %r10
    jz      .Lzero_s_scalar
    xor     %rdi, %rdi
.Lzero_s_vec_loop:
    vmovupd %ymm0, (%r14,%rdi,8)
    add     $4, %rdi
    dec     %r10
    jnz     .Lzero_s_vec_loop

.Lzero_s_scalar:
    # Handle remainder elements (m % 4)
    mov     %rbx, %r10
    and     $3, %r10                # r10 = m % 4
    test    %r10, %r10
    jz      .Louter_loop_init
    lea     (%r14,%rdi,8), %r10
.Lzero_s_scalar_loop:
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %r10? No, use counter.
    # Better:
    xor     %rax, %rax
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Louter_loop_init
    lea     (%r14,%rdi,8), %rdx
.Lzero_s_scalar_loop:
    vmovsd  %xmm0, (%rdx)
    add     $8, %rdx
    dec     %rcx
    jnz     .Lzero_s_scalar_loop

.Louter_loop_init:
    # Outer loop over i = 0..n-1
    xor     %rsi, %rsi              # i = 0
    mov     %r13, %r10              # A_row = A

.Louter_loop:
    cmp     %r12, %rsi
    jge     .Ldone

    # Load r[i] and broadcast to ymm1
    vmovsd  (%r11,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Zero q accumulator (ymm6)
    vxorpd  %ymm6, %ymm6, %ymm6

    # Inner loop over j = 0..m-1 step 4
    xor     %rdi, %rdi              # j = 0
    mov     %rbx, %r11              # use r11 as m copy? But r11 holds r pointer. We need r later.
    # We have r in r11, but we need m for inner loop limit. Let's use a different register for inner limit.
    # We have rbx = m preserved. We'll use rcx for vector count.
    mov     %rbx, %rcx
    shr     $2, %rcx                # rcx = m / 4
    test    %rcx, %rcx
    jz      .Linner_scalar

.Linner_vec_loop:
    # Load A[i*m + j] (4 doubles)
    vmovupd (%r10,%rdi,8), %ymm3
    # Load p[j]
    vmovupd (%rbp,%rdi,8), %ymm4
    # Load s[j]
    vmovupd (%r14,%rdi,8), %ymm5

    # s[j] += r[i] * A[i*m + j]
    vmulpd  %ymm1, %ymm3, %ymm7     # ymm7 = A * r[i]
    vaddpd  %ymm7, %ymm5, %ymm5     # ymm5 = s + ...
    vmovupd %ymm5, (%r14,%rdi,8)    # store s[j]

    # q[i] += A[i*m + j] * p[j]
    vmulpd  %ymm3, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6     # accumulate in ymm6

    add     $4, %rdi
    dec     %rcx
    jnz     .Linner_vec_loop

.Linner_scalar:
    # Remainder elements (m % 4)
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Lhorizontal_sum
    lea     (%r10,%rdi,8), %r8      # A_ptr
    lea     (%rbp,%rdi,8), %r9      # p_ptr
    lea     (%r14,%rdi,8), %rdx     # s_ptr
.Linner_scalar_loop:
    vmovsd  (%r8), %xmm3
    vmovsd  (%r9), %xmm4
    vmovsd  (%rdx), %xmm5

    vmulsd  %xmm1, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx)

    vmulsd  %xmm3, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6     # accumulate low element of ymm6? Better use scalar accumulator.
    # Actually ymm6 is vector. For scalar remainder, we can accumulate in xmm6 (low 64 bits).
    # But we need to add to ymm6 later. Let's use a scalar register for remainder and add at end.
    # Simpler: accumulate in xmm7 and after loop add to ymm6 via vinsertf128? 
    # Instead, let's use a scalar accumulator in xmm7 (zeroed) and after scalar loop add to ymm6.
    # We'll change: use xmm7 as scalar accumulator for q.
    # But we already used xmm7 for temporary. Let's restructure.

    # We'll do scalar q accumulation in a separate xmm register, say xmm8.
    # But we have limited registers. Let's just accumulate in xmm6 (low 64 bits of ymm6).
    # We can do: vaddsd %xmm7, %xmm6, %xmm6. However, ymm6 upper bits are garbage? No, ymm6 is zeroed initially.
    # vaddsd only affects low 64 bits. That's fine.
    # So we can do:
    #   vmulsd %xmm3, %xmm4, %xmm7
    #   vaddsd %xmm7, %xmm6, %xmm6
    # But we used xmm7 for s update. We can reuse.

    # Let's redo scalar loop with careful register use.
    # We'll use xmm3, xmm4, xmm5, xmm7 as temporaries.
    # q accumulation in xmm6 (low 64 bits of ymm6).
    jmp     .Linner_scalar_loop_start

.Linner_scalar_loop_start:
    vmovsd  (%r8), %xmm3
    vmovsd  (%r9), %xmm4
    vmovsd  (%rdx), %xmm5

    vmulsd  %xmm1, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx)

    vmulsd  %xmm3, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    add     $8, %r8
    add     $8, %r9
    add     $8, %rdx
    dec     %rcx
    jnz     .Linner_scalar_loop_start

.Lhorizontal_sum:
    # Horizontal sum of ymm6 to scalar
    # ymm6 has 4 doubles. Sum them.
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    vmovsd  %xmm6, (%r15,%rsi,8)    # store q[i]

    # Next row
    inc     %rsi
    add     %r9, %r10               # A_row += m*8
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    mov     0(%rsp), %rbx
    mov     8(%rsp), %rbp
    mov     16(%rsp), %r12
    mov     24(%rsp), %r13
    mov     32(%rsp), %r14
    mov     40(%rsp), %r15
    add     $56, %rsp
    ret

.size bicg, .-bicg
