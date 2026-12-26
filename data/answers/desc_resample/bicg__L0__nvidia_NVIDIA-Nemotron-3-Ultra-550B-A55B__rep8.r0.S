.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load arguments
    mov    %rdi, %r10          # m
    mov    %rsi, %r11          # n
    mov    %rdx, %rdi          # row_ptr = A
    # %rcx = s (already)
    # %r8  = q (already)
    # %r9  = p (already)
    mov    8(%rsp), %rax       # r (7th argument)

    # Allocate stack space for m8 and m_vec_bytes
    sub    $16, %rsp
    # m8 = m * 8
    lea    (%r10,%r10,4), %rdx # rdx = m*5? Wait, m*8 = m<<3. Better: lea (%r10,%r10,2), %rdx? Actually m*8 = m<<3. Use shl.
    shl    $3, %rdx            # m8 = m * 8
    mov    %rdx, (%rsp)        # store m8
    # m_vec_bytes = (m & -4) * 8
    mov    %r10, %rdx
    and    $-4, %rdx           # round down to multiple of 4
    shl    $3, %rdx            # *8
    mov    %rdx, 8(%rsp)       # store m_vec_bytes

    # Initialize s to zero
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %rdx, %rdx          # byte offset = 0
init_s_vec:
    cmp    8(%rsp), %rdx
    jge    init_s_rem
    vmovupd %ymm0, (%rcx,%rdx)
    add    $32, %rdx
    jmp    init_s_vec
init_s_rem:
    shr    $3, %rdx            # convert to element index
    mov    %r10, %rsi
    sub    %rdx, %rsi          # remainder count
    jz     init_done
init_s_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rdx,8)
    inc    %rdx
    dec    %rsi
    jnz    init_s_scalar
init_done:

    # Outer loop over i
    xor    %rsi, %rsi          # i = 0
outer_loop:
    cmp    %r11, %rsi
    jge    end_outer

    # Broadcast r[i]
    vmovsd (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # q accumulator (scalar)
    vxorpd %xmm2, %xmm2, %xmm2

    # Inner vector loop
    xor    %rdx, %rdx          # byte offset = 0
inner_vec_loop:
    cmp    8(%rsp), %rdx
    jge    inner_rem

    # Load A, p, s
    vmovupd (%rdi,%rdx), %ymm3     # A
    vmovupd (%r9,%rdx), %ymm4      # p
    vmovupd (%rcx,%rdx), %ymm5     # s

    # s += r[i] * A
    vmulpd %ymm1, %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rdx)

    # q += A * p (horizontal sum)
    vmulpd %ymm4, %ymm3, %ymm3     # products
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    add    $32, %rdx
    jmp    inner_vec_loop

inner_rem:
    # Handle remainder elements
    shr    $3, %rdx            # element index
inner_scalar_loop:
    cmp    %r10, %rdx
    jge    inner_done

    vmovsd (%rdi,%rdx,8), %xmm3     # A
    vmovsd (%r9,%rdx,8), %xmm4      # p
    vmovsd (%rcx,%rdx,8), %xmm5     # s

    # s += r[i] * A
    vmulsd %xmm1, %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx,%rdx,8)

    # q += A * p
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    inc    %rdx
    jmp    inner_scalar_loop

inner_done:
    # Store q[i]
    vmovsd %xmm2, (%r8,%rsi,8)

    # Advance row_ptr by m8
    add    (%rsp), %rdi
    inc    %rsi
    jmp    outer_loop

end_outer:
    add    $16, %rsp
    ret
