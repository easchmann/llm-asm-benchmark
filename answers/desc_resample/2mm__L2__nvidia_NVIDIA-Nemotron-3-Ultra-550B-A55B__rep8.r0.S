.section .text
.global mm2
.type mm2, @function

mm2:
    // Prologue: save callee-saved registers and set up frame pointer
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Load stack arguments (B, C, D)
    mov     16(%rbp), %r10          // B
    mov     24(%rbp), %r11          // C
    mov     32(%rbp), %r12          // D

    // Register assignment for sizes (callee-saved)
    mov     %rdi, %r13              // ni
    mov     %rsi, %r14              // nj
    mov     %rdx, %r15              // nk
    mov     %rcx, %rbx              // nl

    // Pointers already in registers:
    // %r8 = tmp, %r9 = A, %r10 = B, %r11 = C, %r12 = D
    // Alpha in %xmm0, Beta in %xmm1

    // ------------------------------------------------------------
    // 1. Zero tmp (ni x nj)
    // ------------------------------------------------------------
    mov     %r14, %rcx              // rcx = nj
    and     $~3, %rcx               // rcx = nj & ~3 (vector limit)
    xor     %rdi, %rdi              // i = 0
zero_i_loop:
    cmp     %rdi, %r13
    jge     zero_i_done
    mov     %rdi, %rax
    imul    %r14, %rax              // rax = i * nj
    lea     (%r8,%rax,8), %rax      // rax = tmp + i*nj*8
    vxorpd  %ymm0, %ymm0, %ymm0     // zero vector
    xor     %rsi, %rsi              // j = 0
zero_j_vec_loop:
    cmp     %rsi, %rcx
    jge     zero_j_scalar_loop
    vmovupd %ymm0, (%rax,%rsi,8)
    add     $4, %rsi
    jmp     zero_j_vec_loop
zero_j_scalar_loop:
    cmp     %rsi, %r14
    jge     zero_j_done
    vmovsd  %xmm0, (%rax,%rsi,8)
    inc     %rsi
    jmp     zero_j_scalar_loop
zero_j_done:
    inc     %rdi
    jmp     zero_i_loop
zero_i_done:

    // ------------------------------------------------------------
    // 2. Compute tmp = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    // ------------------------------------------------------------
    xor     %rdi, %rdi              // i = 0
tmp_i_loop:
    cmp     %rdi, %r13
    jge     tmp_i_done
    xor     %rdx, %rdx              // k = 0
tmp_k_loop:
    cmp     %rdx, %r15
    jge     tmp_k_done
    // Load A[i][k]
    mov     %rdi, %rax
    imul    %r15, %rax              // rax = i * nk
    add     %rdx, %rax              // rax = i*nk + k
    vmovsd  (%r9,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2       // ymm2 = A[i][k] broadcast

    // B_row_k = B + k*nj*8
    mov     %rdx, %rax
    imul    %r14, %rax              // rax = k * nj
    lea     (%r10,%rax,8), %rax     // rax = B_row_k

    // tmp_row_i = tmp + i*nj*8
    mov     %rdi, %rbp
    imul    %r14, %rbp              // rbp = i * nj
    lea     (%r8,%rbp,8), %rbp      // rbp = tmp_row_i

    xor     %rsi, %rsi              // j = 0
tmp_j_vec_loop:
    cmp     %rsi, %rcx
    jge     tmp_j_scalar_loop
    vmovupd (%rax,%rsi,8), %ymm3    // B[k][j:j+4]
    vmovupd (%rbp,%rsi,8), %ymm4    // tmp[i][j:j+4]
    vmulpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rsi,8)
    add     $4, %rsi
    jmp     tmp_j_vec_loop
tmp_j_scalar_loop:
    cmp     %rsi, %r14
    jge     tmp_j_done
    vmovsd  (%rax,%rsi,8), %xmm3
    vmovsd  (%rbp,%rsi,8), %xmm4
    vmulsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%rsi,8)
    inc     %rsi
    jmp     tmp_j_scalar_loop
tmp_j_done:
    inc     %rdx
    jmp     tmp_k_loop
tmp_k_done:
    inc     %rdi
    jmp     tmp_i_loop
tmp_i_done:

    // ------------------------------------------------------------
    // 3. Scale tmp by alpha
    // ------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm0       // ymm0 = alpha
    xor     %rdi, %rdi              // i = 0
scale_tmp_i_loop:
    cmp     %rdi, %r13
    jge     scale_tmp_i_done
    mov     %rdi, %rax
    imul    %r14, %rax
    lea     (%r8,%rax,8), %rax      // tmp_row_i
    xor     %rsi, %rsi
scale_tmp_j_vec_loop:
    cmp     %rsi, %rcx
    jge     scale_tmp_j_scalar_loop
    vmovupd (%rax,%rsi,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%rsi,8)
    add     $4, %rsi
    jmp     scale_tmp_j_vec_loop
scale_tmp_j_scalar_loop:
    cmp     %rsi, %r14
    jge     scale_tmp_j_done
    vmovsd  (%rax,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%rsi,8)
    inc     %rsi
    jmp     scale_tmp_j_scalar_loop
scale_tmp_j_done:
    inc     %rdi
    jmp     scale_tmp_i_loop
scale_tmp_i_done:

    // ------------------------------------------------------------
    // 4. Scale D by beta
    // ------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm1       // ymm1 = beta
    mov     %rbx, %rcx              // rcx = nl
    and     $~3, %rcx               // rcx = nl & ~3
    xor     %rdi, %rdi              // i = 0
scale_D_i_loop:
    cmp     %rdi, %r13
    jge     scale_D_i_done
    mov     %rdi, %rax
    imul    %rbx, %rax              // rax = i * nl
    lea     (%r12,%rax,8), %rax     // D_row_i
    xor     %rsi, %rsi              // l = 0
scale_D_l_vec_loop:
    cmp     %rsi, %rcx
    jge     scale_D_l_scalar_loop
    vmovupd (%rax,%rsi,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rsi,8)
    add     $4, %rsi
    jmp     scale_D_l_vec_loop
scale_D_l_scalar_loop:
    cmp     %rsi, %rbx
    jge     scale_D_l_done
    vmovsd  (%rax,%rsi,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rsi,8)
    inc     %rsi
    jmp     scale_D_l_scalar_loop
scale_D_l_done:
    inc     %rdi
    jmp     scale_D_i_loop
scale_D_i_done:

    // ------------------------------------------------------------
    // 5. D += tmp * C   (ni x nl) += (ni x nj) * (nj x nl)
    // ------------------------------------------------------------
    xor     %rdi, %rdi              // i = 0
d_i_loop:
    cmp     %rdi, %r13
    jge     d_i_done
    // D_row_i = D + i*nl*8
    mov     %rdi, %rax
    imul    %rbx, %rax
    lea     (%r12,%rax,8), %rbp     // rbp = D_row_i
    // tmp_row_i = tmp + i*nj*8
    mov     %rdi, %rax
    imul    %r14, %rax
    lea     (%r8,%rax,8), %r10      // r10 = tmp_row_i
    xor     %rdx, %rdx              // j = 0
d_j_loop:
    cmp     %rdx, %r14
    jge     d_j_done
    // Load tmp[i][j]
    vmovsd  (%r10,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2       // ymm2 = tmp[i][j]
    // C_row_j = C + j*nl*8
    mov     %rdx, %rax
    imul    %rbx, %rax
    lea     (%r11,%rax,8), %rax     // rax = C_row_j
    xor     %rsi, %rsi              // l = 0
d_l_vec_loop:
    cmp     %rsi, %rcx
    jge     d_l_scalar_loop
    vmovupd (%rax,%rsi,8), %ymm3    // C[j][l:l+4]
    vmovupd (%rbp,%rsi,8), %ymm4    // D[i][l:l+4]
    vmulpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rsi,8)
    add     $4, %rsi
    jmp     d_l_vec_loop
d_l_scalar_loop:
    cmp     %rsi, %rbx
    jge     d_l_done
    vmovsd  (%rax,%rsi,8), %xmm3
    vmovsd  (%rbp,%rsi,8), %xmm4
    vmulsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%rsi,8)
    inc     %rsi
    jmp     d_l_scalar_loop
d_l_done:
    inc     %rdx
    jmp     d_j_loop
d_j_done:
    inc     %rdi
    jmp     d_i_loop
d_i_done:

    // ------------------------------------------------------------
    // Epilogue: restore callee-saved registers and return
    // ------------------------------------------------------------
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
