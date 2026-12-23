.globl bicg
.type bicg, @function
bicg:
    # Save callee-saved registers used as loop counters
    push %r12
    push %r13

    # Load the 7th argument (r) from the stack.
    # After two pushes, the original stack pointer is at %rsp+16,
    # so r is at 24(%rsp).
    mov 24(%rsp), %r10        # %r10 = r

    # ============================================================
    # Part 1: Compute q = A * p
    # q has length n, A is n x m row-major, p has length m.
    # ============================================================

    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # Compute m8 = m * 8 (byte stride of a row)
    mov %rdi, %r10
    shl $3, %r10              # %r10 = m8

    # Compute m8_full = (m & ~3) * 8 (byte length of vectorizable part)
    mov %rdi, %r13
    and $~3, %r13
    shl $3, %r13              # %r13 = m8_full

    mov %rdx, %r11            # %r11 = row_ptr = A

    xor %r12, %r12            # %r12 = i = 0
.Lq_outer_loop:
    cmp %rsi, %r12
    jge .Lq_outer_done

    # Clear vector accumulator (4 partial sums) and scalar remainder accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm3, %xmm3, %xmm3

    xor %rax, %rax            # %rax = j (byte offset) = 0
.Lq_inner_vec_loop:
    cmp %r13, %rax
    jge .Lq_inner_vec_done

    vmovupd (%r9, %rax), %ymm1        # load p[j..j+3]
    vmovupd (%r11, %rax), %ymm2       # load A[row_ptr + j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1        # multiply
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate
    add $32, %rax
    jmp .Lq_inner_vec_loop
.Lq_inner_vec_done:

.Lq_inner_scalar_loop:
    cmp %r10, %rax
    jge .Lq_inner_scalar_done

    vmovsd (%r9, %rax), %xmm1         # load p[j]
    vmovsd (%r11, %rax), %xmm2        # load A[row_ptr + j]
    vmulsd %xmm2, %xmm1, %xmm1        # multiply
    vaddsd %xmm1, %xmm3, %xmm3        # accumulate scalar
    add $8, %rax
    jmp .Lq_inner_scalar_loop
.Lq_inner_scalar_done:

    # Horizontal sum of the 4 lanes in %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar remainder
    vaddsd %xmm3, %xmm0, %xmm0

    # Store q[i]
    vmovsd %xmm0, (%r8, %r12, 8)

    # Advance to next row
    add %r10, %r11            # row_ptr += m8
    inc %r12
    jmp .Lq_outer_loop
.Lq_outer_done:

    # ============================================================
    # Part 2: Compute s = A^T * r
    # s has length m, r has length n.
    # ============================================================

    # Reload r (overwritten in Part 1)
    mov 24(%rsp), %r10        # %r10 = r

    # Zero the output vector s (length m)
    mov %rdi, %r8
    shl $3, %r8               # %r8 = m8
    mov %rdi, %r13
    and $~3, %r13
    shl $3, %r13              # %r13 = m8_full

    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Ls_zero_vec_loop:
    cmp %r13, %rax
    jge .Ls_zero_vec_done
    vmovupd %ymm0, (%rcx, %rax)
    add $32, %rax
    jmp .Ls_zero_vec_loop
.Ls_zero_vec_done:
.Ls_zero_scalar_loop:
    cmp %r8, %rax
    jge .Ls_zero_scalar_done
    vmovsd %xmm0, (%rcx, %rax)
    add $8, %rax
    jmp .Ls_zero_scalar_loop
.Ls_zero_scalar_done:

    # Outer loop over rows of A (i = 0..n-1)
    xor %r12, %r12            # %r12 = i = 0
    mov %rdx, %r11            # %r11 = row_ptr = A
.Ls_outer_loop:
    cmp %rsi, %r12
    jge .Ls_outer_done

    # Broadcast r[i] to all lanes of %ymm4
    vmovsd (%r10, %r12, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    xor %rax, %rax            # %rax = j (byte offset) = 0
.Ls_inner_vec_loop:
    cmp %r13, %rax
    jge .Ls_inner_vec_done

    vmovupd (%rcx, %rax), %ymm0         # load s[j..j+3]
    vmovupd (%r11, %rax), %ymm1         # load A[row_ptr + j..j+3]
    vmulpd %ymm4, %ymm1, %ymm1          # ymm1 = r_i * A_chunk
    vaddpd %ymm1, %ymm0, %ymm0          # accumulate
    vmovupd %ymm0, (%rcx, %rax)         # store s[j..j+3]
    add $32, %rax
    jmp .Ls_inner_vec_loop
.Ls_inner_vec_done:

.Ls_inner_scalar_loop:
    cmp %r8, %rax
    jge .Ls_inner_scalar_done

    vmovsd (%rcx, %rax), %xmm0          # load s[j]
    vmovsd (%r11, %rax), %xmm1          # load A[row_ptr + j]
    vmulsd %xmm4, %xmm1, %xmm1          # multiply by r_i (low lane of ymm4)
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx, %rax)          # store s[j]
    add $8, %rax
    jmp .Ls_inner_scalar_loop
.Ls_inner_scalar_done:

    # Next row
    add %r8, %r11             # row_ptr += m8
    inc %r12
    jmp .Ls_outer_loop
.Ls_outer_done:

    # Restore callee-saved registers and return
    pop %r13
    pop %r12
    ret

.size bicg, .-bicg
