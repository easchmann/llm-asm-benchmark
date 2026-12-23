.section .text
.globl mm2
.type mm2, @function
mm2:
    # Load stack arguments B, C, D (caller-saved registers)
    mov     8(%rsp), %r10          # B
    mov     16(%rsp), %r11         # C
    mov     24(%rsp), %rax         # D
    push    %r11                   # save C
    push    %rax                   # save D

    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Assign callee-saved registers for sizes and pointers
    mov     %rdi, %rbx             # ni
    mov     %rsi, %rbp             # nj
    mov     %rdx, %r12             # nk
    mov     %rcx, %r13             # nl
    mov     %r8, %r14              # tmp
    mov     %r9, %r15              # A
    # B in %r10, C and D saved on stack

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0      # alpha
    vbroadcastsd %xmm1, %ymm1      # beta

    # Compute nj8 = nj * 8 (stride for B and tmp rows)
    lea     (,%rbp,8), %r11        # %r11 = nj8

    # ------------------------------------------------------------------
    # Zero tmp (size ni * nj)
    # ------------------------------------------------------------------
    mov     %rbx, %rax
    imul    %rbp, %rax             # %rax = ni * nj (total elements)
    vxorpd  %ymm2, %ymm2, %ymm2    # zero vector
    xor     %rdx, %rdx             # element index

.Lzero_vec_loop:
    lea     4(%rdx), %rcx
    cmp     %rax, %rcx
    jg      .Lzero_vec_done
    vmovupd %ymm2, (%r14, %rdx, 8)
    add     $4, %rdx
    jmp     .Lzero_vec_loop

.Lzero_vec_done:
    cmp     %rax, %rdx
    jge     .Lzero_done
.Lzero_scalar_loop:
    vmovsd  %xmm2, (%r14, %rdx, 8)
    inc     %rdx
    cmp     %rax, %rdx
    jl      .Lzero_scalar_loop
.Lzero_done:

    # ------------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # ------------------------------------------------------------------
    xor     %rdi, %rdi             # i = 0
.Li_loop:
    cmp     %rbx, %rdi
    jge     .Li_loop_done

    # tmp_row_ptr = tmp + i * nj * 8
    mov     %rdi, %rax
    imul    %rbp, %rax             # i * nj
    shl     $3, %rax               # *8
    add     %r14, %rax
    mov     %rax, %rcx             # %rcx = tmp_row_ptr

    # A_row_ptr = A + i * nk * 8
    mov     %rdi, %rax
    imul    %r12, %rax             # i * nk
    shl     $3, %rax
    add     %r15, %rax
    mov     %rax, %r8              # %r8 = A_row_ptr

    # B_row_ptr = B (for k=0)
    mov     %r10, %r9              # %r9 = B_row_ptr

    xor     %rsi, %rsi             # k = 0
.Lk_loop:
    cmp     %r12, %rsi
    jge     .Lk_loop_done

    # Load A_ik and compute alpha * A_ik
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3    # %xmm3 = alpha * A_ik (scalar)
    vbroadcastsd %xmm3, %ymm2      # %ymm2 = broadcasted alpha*A_ik

    # Vector loop over j
    xor     %rdx, %rdx             # j = 0
.Lvec_loop:
    lea     4(%rdx), %rax
    cmp     %rbp, %rax
    jg      .Lvec_done
    vmovupd (%r9, %rdx, 8), %ymm3      # load B_vec
    vmovupd (%rcx, %rdx, 8), %ymm4     # load tmp_vec
    vmulpd  %ymm2, %ymm3, %ymm3        # %ymm3 = alpha*A_ik * B_vec
    vaddpd  %ymm3, %ymm4, %ymm4        # %ymm4 = tmp_vec + ...
    vmovupd %ymm4, (%rcx, %rdx, 8)     # store tmp_vec
    add     $4, %rdx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar cleanup for remaining j
    cmp     %rbp, %rdx
    jge     .Lscalar_done
.Lscalar_loop:
    vmovsd  (%r9, %rdx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rcx, %rdx, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx, %rdx, 8)
    inc     %rdx
    cmp     %rbp, %rdx
    jl      .Lscalar_loop
.Lscalar_done:

    # Advance pointers for next k
    add     $8, %r8                  # A_row_ptr += 8
    add     %r11, %r9                # B_row_ptr += nj8
    inc     %rsi
    jmp     .Lk_loop
.Lk_loop_done:

    inc     %rdi
    jmp     .Li_loop
.Li_loop_done:

    # ------------------------------------------------------------------
    # Restore C and D from stack (callee-saved registers still on stack)
    # Stack layout after 8 pushes: [R15][R14][R13][R12][RBP][RBX][D_pushed][C_pushed][ret][B][C][D]
    # Offsets from current %rsp (points to R15):
    # C_pushed at 56(%rsp), D_pushed at 48(%rsp)
    # ------------------------------------------------------------------
    mov     56(%rsp), %r11           # C base
    mov     48(%rsp), %r10           # D base

    # ------------------------------------------------------------------
    # Scale D by beta: D = beta * D
    # ------------------------------------------------------------------
    mov     %rbx, %rax
    imul    %r13, %rax               # %rax = ni * nl (total elements of D)
    xor     %rdx, %rdx               # element index
.Lscale_vec_loop:
    lea     4(%rdx), %rcx
    cmp     %rax, %rcx
    jg      .Lscale_vec_done
    vmovupd (%r10, %rdx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2      # multiply by beta
    vmovupd %ymm2, (%r10, %rdx, 8)
    add     $4, %rdx
    jmp     .Lscale_vec_loop
.Lscale_vec_done:
    cmp     %rax, %rdx
    jge     .Lscale_done
.Lscale_scalar_loop:
    vmovsd  (%r10, %rdx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rdx, 8)
    inc     %rdx
    cmp     %rax, %rdx
    jl      .Lscale_scalar_loop
.Lscale_done:

    # ------------------------------------------------------------------
    # Second multiplication: D += tmp * C
    # tmp: ni x nj (R14), C: nj x nl (R11), D: ni x nl (R10)
    # ------------------------------------------------------------------
    # Compute nl8 = nl * 8
    lea     (,%r13,8), %r12          # %r12 = nl8

    xor     %rdi, %rdi               # i = 0
.Li_loop2:
    cmp     %rbx, %rdi
    jge     .Li_loop2_done

    # D_row_ptr = D + i * nl * 8
    mov     %rdi, %rax
    imul    %r13, %rax               # i * nl
    shl     $3, %rax
    add     %r10, %rax
    mov     %rax, %rcx               # %rcx = D_row_ptr

    # tmp_row_ptr = tmp + i * nj * 8
    mov     %rdi, %rax
    imul    %rbp, %rax               # i * nj
    shl     $3, %rax
    add     %r14, %rax
    mov     %rax, %r8                # %r8 = tmp_row_ptr

    xor     %rsi, %rsi               # k = 0
.Lk_loop2:
    cmp     %rbp, %rsi
    jge     .Lk_loop2_done

    # Load tmp_ik and broadcast
    vmovsd  (%r8, %rsi, 8), %xmm3
    vbroadcastsd %xmm3, %ymm2        # %ymm2 = broadcasted tmp_ik

    # C_row_ptr = C + k * nl * 8
    mov     %rsi, %rax
    imul    %r13, %rax               # k * nl
    shl     $3, %rax
    add     %r11, %rax
    mov     %rax, %r9                # %r9 = C_row_ptr

    # Vector loop over j
    xor     %rdx, %rdx               # j = 0
.Lvec_loop2:
    lea     4(%rdx), %rax
    cmp     %r13, %rax
    jg      .Lvec_done2
    vmovupd (%r9, %rdx, 8), %ymm3        # load C_vec
    vmovupd (%rcx, %rdx, 8), %ymm4       # load D_vec
    vmulpd  %ymm2, %ymm3, %ymm3          # %ymm3 = tmp_ik * C_vec
    vaddpd  %ymm3, %ymm4, %ymm4          # %ymm4 = D_vec + ...
    vmovupd %ymm4, (%rcx, %rdx, 8)       # store D_vec
    add     $4, %rdx
    jmp     .Lvec_loop2

.Lvec_done2:
    # Scalar cleanup for remaining j
    cmp     %r13, %rdx
    jge     .Lscalar_done2
.Lscalar_loop2:
    vmovsd  (%r9, %rdx, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3          # %xmm2 holds tmp_ik (low 64 bits of %ymm2)
    vmovsd  (%rcx, %rdx, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %rdx, 8)
    inc     %rdx
    cmp     %r13, %rdx
    jl      .Lscalar_loop2
.Lscalar_done2:

    inc     %rsi
    jmp     .Lk_loop2
.Lk_loop2_done:

    inc     %rdi
    jmp     .Li_loop2
.Li_loop2_done:

    # ------------------------------------------------------------------
    # Epilogue: restore callee-saved registers and clean up saved C, D
    # ------------------------------------------------------------------
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    add     $16, %rsp                # discard saved C and D
    vzeroupper                       # avoid AVX-SSE transition penalty
    ret

.size mm2, .-mm2
