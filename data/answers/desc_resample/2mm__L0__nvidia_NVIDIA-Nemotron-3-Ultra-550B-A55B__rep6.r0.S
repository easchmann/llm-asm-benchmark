.globl mm2
.type mm2, @function
mm2:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load stack arguments (B, C, D) - after 6 pushes they are at 56,64,72(%rsp)
    mov 56(%rsp), %r10    # B
    mov 64(%rsp), %r11    # C
    mov 72(%rsp), %r14    # D

    # Move register arguments to working registers
    mov %rdi, %rbx        # ni
    mov %rsi, %rbp        # nj
    mov %rdx, %r9         # nk
    mov %rcx, %r13        # nl
    # r8 = tmp (already in place)
    mov %r9, %r12         # A (from r9)
    # alpha in xmm0, beta in xmm1

    # Compute strides (in bytes)
    mov %r9, %r15
    sal $3, %r15          # stride_A = nk * 8
    mov %rbp, %rdi
    sal $3, %rdi          # stride_tmp = nj * 8
    mov %r13, %rsi
    sal $3, %rsi          # stride_C = nl * 8

    # Save nl and D_base on stack (free r13, r14 for temporaries)
    push %r13             # nl
    push %r14             # D_base

    # ------------------------------------------------------------------
    # Zero tmp (ni * nj elements)
    # ------------------------------------------------------------------
    vxorpd %ymm4, %ymm4, %ymm4       # zero vector
    mov %rbx, %rax
    imul %rbp, %rax                  # rax = ni * nj (total elements)
    mov %rax, %rcx                   # rcx = total elements
    shr $2, %rax                     # rax = vector count
    xor %rdx, %rdx                   # element index
    test %rax, %rax
    jz 1f
.zero_vec_loop:
    vmovupd %ymm4, (%r8, %rdx, 8)    # store 4 doubles
    add $4, %rdx
    dec %rax
    jnz .zero_vec_loop
1:
    and $3, %rcx                     # remainder elements
    jz .zero_done
.zero_scalar_loop:
    vmovsd %xmm4, (%r8, %rdx, 8)
    inc %rdx
    dec %rcx
    jnz .zero_scalar_loop
.zero_done:

    # ------------------------------------------------------------------
    # First part: tmp += alpha * A * B
    # ------------------------------------------------------------------
    # Precompute nj_minus_4 for vector loop bound
    mov %rbp, %r14
    sub $4, %r14                  # r14 = nj - 4

    xor %rcx, %rcx                # k = 0
    mov %r10, %rax                # B_row = B_base
.k_loop:
    cmp %rcx, %r9
    jge .k_loop_end

    # Initialize i-loop pointers
    mov %r8, %r11                 # tmp_row = tmp_base
    lea (%r12, %rcx, 8), %r10     # A_ptr = A_base + k*8

    xor %rdx, %rdx                # i = 0
.i_loop:
    cmp %rdx, %rbx
    jge .i_loop_end

    # Load A_ik and compute factor = alpha * A_ik
    vmovsd (%r10), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2    # multiply by alpha
    vbroadcastsd %xmm2, %ymm2     # broadcast factor to ymm2

    # Inner j loop
    xor %r13, %r13                # j = 0
.j_loop:
    cmp %r13, %r14
    jg .j_remainder

    # Vectorized update (4 doubles)
    vmovupd (%r11, %r13, 8), %ymm3
    vmovupd (%rax, %r13, 8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %r13, 8)
    add $4, %r13
    jmp .j_loop

.j_remainder:
    cmp %r13, %rbp
    jge .j_loop_end
    vmovsd (%r11, %r13, 8), %xmm3
    vmovsd (%rax, %r13, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r11, %r13, 8)
    inc %r13
    jmp .j_remainder

.j_loop_end:
    # Next i
    add %rdi, %r11                # tmp_row += stride_tmp
    add %r15, %r10                # A_ptr += stride_A
    inc %rdx
    jmp .i_loop

.i_loop_end:
    # Next k
    add %rdi, %rax                # B_row += stride_tmp
    inc %rcx
    jmp .k_loop

.k_loop_end:

    # ------------------------------------------------------------------
    # Second part: D = beta * D + tmp * C
    # ------------------------------------------------------------------
    # Restore nl and D_base
    pop %r14                      # D_base
    pop %r9                       # nl

    # Scale D by beta
    vbroadcastsd %xmm1, %ymm1     # broadcast beta
    mov %r14, %rax                # D_row = D_base
    xor %rcx, %rcx                # i = 0
.scale_i_loop:
    cmp %rcx, %rbx
    jge .scale_done

    mov %r9, %r10
    sub $4, %r10                  # r10 = nl - 4
    xor %rdx, %rdx                # j = 0
.scale_j_loop:
    cmp %rdx, %r10
    jg .scale_j_remainder
    vmovupd (%rax, %rdx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax, %rdx, 8)
    add $4, %rdx
    jmp .scale_j_loop

.scale_j_remainder:
    cmp %rdx, %r9
    jge .scale_j_end
    vmovsd (%rax, %rdx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rax, %rdx, 8)
    inc %rdx
    jmp .scale_j_remainder

.scale_j_end:
    add %rsi, %rax                # D_row += stride_D
    inc %rcx
    jmp .scale_i_loop

.scale_done:

    # Accumulate tmp * C into D
    xor %rcx, %rcx                # k = 0
.accum_k_loop:
    cmp %rcx, %rbp                # nj
    jge .accum_done

    # tmp_ik_ptr = tmp_base + k*8
    lea (%r8, %rcx, 8), %r12
    # C_row_base = C_base + k*stride_C
    mov %rcx, %rax
    imul %rsi, %rax
    lea (%r11, %rax), %r13
    # D_row_ptr = D_base
    mov %r14, %r15

    xor %rdx, %rdx                # i = 0
.accum_i_loop:
    cmp %rdx, %rbx                # ni
    jge .accum_i_end

    # Load t = tmp[i][k]
    vmovsd (%r12), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # j loop over nl
    mov %r9, %rax
    sub $4, %rax                  # rax = nl - 4
    xor %r10, %r10                # j = 0
.accum_vec_loop:
    cmp %r10, %rax
    jg .accum_remainder
    vmovupd (%r15, %r10, 8), %ymm3
    vmovupd (%r13, %r10, 8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r15, %r10, 8)
    add $4, %r10
    jmp .accum_vec_loop

.accum_remainder:
    cmp %r10, %r9
    jge .accum_j_end
    vmovsd (%r15, %r10, 8), %xmm3
    vmovsd (%r13, %r10, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r15, %r10, 8)
    inc %r10
    jmp .accum_remainder

.accum_j_end:
    add %rdi, %r12                # tmp_ik_ptr += stride_tmp
    add %rsi, %r15                # D_row_ptr += stride_D
    inc %rdx
    jmp .accum_i_loop

.accum_i_end:
    inc %rcx
    jmp .accum_k_loop

.accum_done:

    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
