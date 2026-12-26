.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Integer arguments: ni, nj, nk, nl */
    mov     %rdi, %r12          # ni
    mov     %rsi, %r13          # nj
    mov     %rdx, %r14          # nk
    mov     %rcx, %r15          # nl

    /* Floating-point arguments: alpha, beta */
    movapd  %xmm0, %xmm6        # alpha
    movapd  %xmm1, %xmm7        # beta

    /* Load pointer arguments from stack (after 6 pushes, rsp = original_rsp - 48) */
    mov     56(%rsp), %rbx      # tmp
    mov     64(%rsp), %rbp      # A
    mov     72(%rsp), %r9       # B
    mov     80(%rsp), %r10      # C
    mov     88(%rsp), %r11      # D

    /* Allocate stack space for constants and saved C, D */
    sub     $48, %rsp
    /* nj8 = nj * 8 */
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, (%rsp)
    /* nk8 = nk * 8 */
    mov     %r14, %rax
    shl     $3, %rax
    mov     %rax, 8(%rsp)
    /* nl8 = nl * 8 */
    mov     %r15, %rax
    shl     $3, %rax
    mov     %rax, 16(%rsp)
    /* Save C and D pointers (will be restored later) */
    mov     %r10, 24(%rsp)
    mov     %r11, 32(%rsp)

    /* ------------------------------------------------------------------ */
    /* 1. Initialize tmp (ni x nj) to zero                                */
    /* ------------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0         # zero vector
    xor     %rcx, %rcx                  # i = 0
init_i_loop:
    cmp     %r12, %rcx
    jge     init_done
    /* tmp_row_ptr = tmp + i * nj8 */
    mov     %rbx, %rdi
    mov     (%rsp), %rax                # nj8
    imul    %rcx, %rax
    add     %rax, %rdi
    xor     %rax, %rax                  # j = 0
init_j_loop:
    cmp     %r13, %rax
    jge     init_i_next
    lea     4(%rax), %rdx
    cmp     %r13, %rdx
    jg      init_scalar
    vmovupd %ymm0, (%rdi,%rax,8)
    add     $4, %rax
    jmp     init_j_loop
init_scalar:
    movq    $0, (%rdi,%rax,8)
    inc     %rax
    jmp     init_j_loop
init_i_next:
    inc     %rcx
    jmp     init_i_loop
init_done:

    /* ------------------------------------------------------------------ */
    /* 2. Compute tmp = alpha * A * B  (tmp is ni x nj)                   */
    /*    Using rank-1 updates over k.                                    */
    /* ------------------------------------------------------------------ */
    xor     %rdx, %rdx                  # k = 0
    mov     %r9, %r8                    # B_row_ptr = B
tmp_k_loop:
    cmp     %r14, %rdx
    jge     tmp_k_done
    mov     %rbp, %rsi                  # A_row_ptr = A
    mov     %rbx, %rdi                  # tmp_row_ptr = tmp
    xor     %rcx, %rcx                  # i = 0
tmp_i_loop:
    cmp     %r12, %rcx
    jge     tmp_i_done
    /* Load a = A[i][k] */
    movsd   (%rsi,%rdx,8), %xmm0
    mulsd   %xmm6, %xmm0                # a * alpha
    vbroadcastsd %xmm0, %ymm0
    /* Inner loop over j */
    xor     %rax, %rax                  # j = 0
tmp_j_loop:
    cmp     %r13, %rax
    jge     tmp_j_done
    lea     4(%rax), %r10               # use r10 as temporary (C saved on stack)
    cmp     %r13, %r10
    jg      tmp_j_scalar
    /* Vectorized: 4 doubles */
    vmovupd (%r8,%rax,8), %ymm1         # b_vec
    vmovupd (%rdi,%rax,8), %ymm2        # t_vec
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rax,8)
    add     $4, %rax
    jmp     tmp_j_loop
tmp_j_scalar:
    movsd   (%r8,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdi,%rax,8), %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    inc     %rax
    jmp     tmp_j_loop
tmp_j_done:
    /* Advance A_row_ptr by nk8, tmp_row_ptr by nj8 */
    mov     8(%rsp), %rax               # nk8
    add     %rax, %rsi
    mov     (%rsp), %rax                # nj8
    add     %rax, %rdi
    inc     %rcx
    jmp     tmp_i_loop
tmp_i_done:
    /* Advance B_row_ptr by nj8 */
    mov     (%rsp), %rax                # nj8
    add     %rax, %r8
    inc     %rdx
    jmp     tmp_k_loop
tmp_k_done:

    /* ------------------------------------------------------------------ */
    /* 3. Scale D by beta  (D is ni x nl)                                 */
    /* ------------------------------------------------------------------ */
    vbroadcastsd %xmm7, %ymm7           # broadcast beta
    mov     16(%rsp), %r8               # nl8
    mov     %r11, %rsi                  # D_row_ptr = D
    xor     %rcx, %rcx                  # i = 0
scale_i_loop:
    cmp     %r12, %rcx
    jge     scale_done
    xor     %rax, %rax                  # l = 0
scale_l_loop:
    cmp     %r15, %rax
    jge     scale_i_next
    lea     4(%rax), %r10               # temporary
    cmp     %r15, %r10
    jg      scale_scalar
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    add     $4, %rax
    jmp     scale_l_loop
scale_scalar:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    inc     %rax
    jmp     scale_l_loop
scale_i_next:
    add     %r8, %rsi
    inc     %rcx
    jmp     scale_i_loop
scale_done:

    /* Restore C pointer (D pointer still in r11) */
    mov     24(%rsp), %r10              # C

    /* ------------------------------------------------------------------ */
    /* 4. Compute D += tmp * C   (tmp: ni x nj, C: nj x nl)               */
    /*    Using rank-1 updates over j.                                    */
    /* ------------------------------------------------------------------ */
    mov     (%rsp), %r8                 # nj8
    mov     16(%rsp), %r9               # nl8
    xor     %rdx, %rdx                  # j = 0
    mov     %r10, %rsi                  # C_row_ptr = C
tmp_c_j_loop:
    cmp     %r13, %rdx
    jge     tmp_c_done
    mov     %rbx, %rdi                  # tmp_row_ptr = tmp
    mov     %r11, %rbp                  # D_row_ptr = D
    xor     %rcx, %rcx                  # i = 0
tmp_c_i_loop:
    cmp     %r12, %rcx
    jge     tmp_c_i_done
    /* Load t = tmp[i][j] */
    movsd   (%rdi,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    /* Inner loop over l */
    xor     %rax, %rax                  # l = 0
tmp_c_l_loop:
    cmp     %r15, %rax
    jge     tmp_c_l_done
    lea     4(%rax), %r14               # temporary (r14 is callee-saved, pushed earlier)
    cmp     %r15, %r14
    jg      tmp_c_l_scalar
    vmovupd (%rsi,%rax,8), %ymm1        # c_vec
    vmovupd (%rbp,%rax,8), %ymm2        # d_vec
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)
    add     $4, %rax
    jmp     tmp_c_l_loop
tmp_c_l_scalar:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rbp,%rax,8), %xmm1
    movsd   %xmm1, (%rbp,%rax,8)
    inc     %rax
    jmp     tmp_c_l_loop
tmp_c_l_done:
    /* Next i */
    add     %r8, %rdi                   # tmp_row_ptr += nj8
    add     %r9, %rbp                   # D_row_ptr += nl8
    inc     %rcx
    jmp     tmp_c_i_loop
tmp_c_i_done:
    /* Next j */
    add     %r9, %rsi                   # C_row_ptr += nl8
    inc     %rdx
    jmp     tmp_c_j_loop
tmp_c_done:

    /* Epilogue: restore stack and registers */
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm2, .-mm2
