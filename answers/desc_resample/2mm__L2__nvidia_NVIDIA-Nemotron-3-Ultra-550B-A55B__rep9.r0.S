.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments into registers
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # nl
    mov %xmm0, %xmm2        # alpha
    mov %xmm1, %xmm3        # beta
    mov %r8, %rbx           # tmp
    mov %r9, %rbp           # A
    mov 56(%rsp), %r10      # B
    mov 64(%rsp), %r11      # C
    mov 72(%rsp), %rdi      # D

    # ------------------------------------------------------------------
    # Step 1: Zero tmp (ni x nj)
    # ------------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rbx, %r8           # row pointer = tmp_base
    xor %rax, %rax          # i = 0
.Lzero_i_loop:
    cmp %r12, %rax
    jge .Lzero_done
    mov %r13, %rcx          # nj
    mov %rcx, %rdx
    shr $2, %rdx            # vector count
    test %rdx, %rdx
    jz .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %rdx
    jnz .Lzero_vec
.Lzero_scalar:
    and $3, %rcx
    jz .Lzero_next_row
    vxorpd %xmm1, %xmm1, %xmm1
.Lzero_scalar_loop:
    vmovsd %xmm1, (%r8)
    add $8, %r8
    dec %rcx
    jnz .Lzero_scalar_loop
.Lzero_next_row:
    lea (%r8, %r13, 8), %r8 # advance by nj*8
    inc %rax
    jmp .Lzero_i_loop
.Lzero_done:

    # ------------------------------------------------------------------
    # Step 2: tmp = alpha * A * B
    # Register usage:
    #   RAX = i, RCX = k, RDX = j_vec_count
    #   R8  = tmp_row_start, R9 = tmp_ptr
    #   R10 = B_base, R11 = A_row_start
    #   RSI = B_row_start, RDI = B_ptr
    # Save R11 (C_base) and RDI (D_base) because we reuse them
    # ------------------------------------------------------------------
    push %r11
    push %rdi

    mov %rbx, %r8           # tmp_row_start = tmp_base
    mov %rbp, %r11          # A_row_start = A_base
    # R10 already holds B_base

    xor %rax, %rax          # i = 0
.Li_loop1:
    cmp %r12, %rax
    jge .Li_loop1_done

    mov %r10, %rsi          # B_row_start = B_base
    xor %rcx, %rcx          # k = 0
.Lk_loop1:
    cmp %r14, %rcx
    jge .Lk_loop1_done

    # Load A_ik = A[A_row_start + k*8]
    vmovsd (%r11, %rcx, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4

    # j loop
    mov %r8, %r9            # tmp_ptr = tmp_row_start
    mov %rsi, %rdi          # B_ptr = B_row_start
    mov %r13, %rdx
    shr $2, %rdx
    test %rdx, %rdx
    jz .Lj_scalar1
.Lj_vec1:
    vmovupd (%rdi), %ymm5
    vmovupd (%r9), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%r9)
    add $32, %r9
    add $32, %rdi
    dec %rdx
    jnz .Lj_vec1
.Lj_scalar1:
    mov %r13, %rdx
    and $3, %rdx
    jz .Lj_done1
.Lj_scalar_loop1:
    vmovsd (%rdi), %xmm5
    vmovsd (%r9), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd %xmm6, (%r9)
    add $8, %r9
    add $8, %rdi
    dec %rdx
    jnz .Lj_scalar_loop1
.Lj_done1:

    # Next k
    lea (%rsi, %r13, 8), %rsi   # B_row_start += nj*8
    inc %rcx
    jmp .Lk_loop1
.Lk_loop1_done:

    # Next i
    lea (%r8, %r13, 8), %r8     # tmp_row_start += nj*8
    lea (%r11, %r14, 8), %r11   # A_row_start += nk*8
    inc %rax
    jmp .Li_loop1
.Li_loop1_done:

    pop %rdi
    pop %r11

    # ------------------------------------------------------------------
    # Step 3: D = beta * D + tmp * C
    # Register usage:
    #   RAX = i, RCX = j, RDX = l_vec_count
    #   R8  = D_row_start, R9 = D_ptr_run
    #   R10 = tmp_row_ptr, R11 = C_base
    #   RSI = C_row_start, RDI = tmp_ij_ptr / C_ptr_run
    # ------------------------------------------------------------------
    vbroadcastsd %xmm3, %ymm3   # broadcast beta

    mov %rdi, %r8               # D_row_start = D_base
    mov %rbx, %r10              # tmp_row_ptr = tmp_base
    mov %r11, %rsi              # C_row_start = C_base
    # R11 keeps C_base

    xor %rax, %rax              # i = 0
.Li_loop2:
    cmp %r12, %rax
    jge .Li_loop2_done

    # Scale D_row by beta
    mov %r8, %r9                # D_ptr_run = D_row_start
    mov %r15, %rdx              # nl
    shr $2, %rdx
    test %rdx, %rdx
    jz .Lscale_scalar
.Lscale_vec:
    vmovupd (%r9), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9)
    add $32, %r9
    dec %rdx
    jnz .Lscale_vec
.Lscale_scalar:
    mov %r15, %rdx
    and $3, %rdx
    jz .Lscale_done
.Lscale_scalar_loop:
    vmovsd (%r9), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r9)
    add $8, %r9
    dec %rdx
    jnz .Lscale_scalar_loop
.Lscale_done:

    # j loop
    xor %rcx, %rcx              # j = 0
.Lj_loop2:
    cmp %r13, %rcx
    jge .Lj_loop2_done

    # tmp_ij_ptr = tmp_row_ptr + j*8
    lea (%r10, %rcx, 8), %rdi
    vmovsd (%rdi), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # l loop
    mov %r8, %r9                # D_ptr_run = D_row_start
    mov %rsi, %rdi              # C_ptr_run = C_row_start
    mov %r15, %rdx              # nl
    shr $2, %rdx
    test %rdx, %rdx
    jz .Ll_scalar
.Ll_vec:
    vmovupd (%rdi), %ymm5
    vmovupd (%r9), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%r9)
    add $32, %r9
    add $32, %rdi
    dec %rdx
    jnz .Ll_vec
.Ll_scalar:
    mov %r15, %rdx
    and $3, %rdx
    jz .Ll_done
.Ll_scalar_loop:
    vmovsd (%rdi), %xmm5
    vmovsd (%r9), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd %xmm6, (%r9)
    add $8, %r9
    add $8, %rdi
    dec %rdx
    jnz .Ll_scalar_loop
.Ll_done:

    # Next j
    lea (%rsi, %r15, 8), %rsi   # C_row_start += nl*8
    inc %rcx
    jmp .Lj_loop2
.Lj_loop2_done:

    # Next i
    lea (%r8, %r15, 8), %r8     # D_row_start += nl*8
    lea (%r10, %r13, 8), %r10   # tmp_row_ptr += nj*8
    mov %r11, %rsi              # reset C_row_start = C_base
    inc %rax
    jmp .Li_loop2
.Li_loop2_done:

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size mm2, .-mm2
