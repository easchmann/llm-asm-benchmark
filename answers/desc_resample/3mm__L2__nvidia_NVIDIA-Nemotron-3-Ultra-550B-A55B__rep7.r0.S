.section .text
.globl mm3
.type mm3, @function

.macro MATMUL M_off, K_off, N_off, A_off, B_off, C_off
    /* Load dimensions and pointers */
    mov M_off(%rsp), %r12       /* M */
    mov K_off(%rsp), %r14       /* K */
    mov N_off(%rsp), %r13       /* N */
    mov A_off(%rsp), %rbx       /* A_ptr */
    mov B_off(%rsp), %rbp       /* B_ptr */
    mov C_off(%rsp), %r15       /* C_ptr */

    /* Zero C matrix (M x N) */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Lzero_i_loop\@:
    cmp %r12, %rax
    jge .Lzero_i_done\@
    mov %rax, %r8
    imul %r13, %r8              /* r8 = i * N */
    lea (%r15, %r8, 8), %r9     /* r9 = C_ptr + i*N*8 */
    xor %rdx, %rdx
.Lzero_j_vec\@:
    lea 4(%rdx), %r10
    cmp %r13, %r10
    jg .Lzero_j_scalar\@
    vmovupd %ymm0, (%r9, %rdx, 8)
    add $4, %rdx
    jmp .Lzero_j_vec\@
.Lzero_j_scalar\@:
    cmp %r13, %rdx
    jge .Lzero_j_done\@
    vmovq %xmm0, (%r9, %rdx, 8)
    inc %rdx
    jmp .Lzero_j_scalar\@
.Lzero_j_done\@:
    inc %rax
    jmp .Lzero_i_loop\@
.Lzero_i_done\@:

    /* Main multiplication: C = A * B */
    xor %rax, %rax              /* i = 0 */
.Li_loop\@:
    cmp %r12, %rax
    jge .Li_done\@

    /* A_base = A_ptr + i*K*8 */
    mov %rax, %r8
    imul %r14, %r8              /* r8 = i*K */
    lea (%rbx, %r8, 8), %r8     /* r8 = A_base */

    /* C_base = C_ptr + i*N*8 */
    mov %rax, %r9
    imul %r13, %r9              /* r9 = i*N */
    lea (%r15, %r9, 8), %r11    /* r11 = C_base */

    xor %rcx, %rcx              /* k = 0 */
.Lk_loop\@:
    cmp %r14, %rcx
    jge .Lk_done\@

    /* Load a = A[A_base + k*8] and broadcast */
    vmovsd (%r8, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* B_base = B_ptr + k*N*8 */
    mov %rcx, %r10
    imul %r13, %r10             /* r10 = k*N */
    lea (%rbp, %r10, 8), %r10   /* r10 = B_base */

    xor %rdx, %rdx              /* j = 0 */
.Lj_vec_loop\@:
    lea 4(%rdx), %r9
    cmp %r13, %r9
    jg .Lj_scalar_loop\@

    vmovupd (%r10, %rdx, 8), %ymm1   /* load 4 doubles from B */
    vmovupd (%r11, %rdx, 8), %ymm2   /* load 4 doubles from C */
    vmulpd %ymm1, %ymm0, %ymm3       /* ymm3 = a * B */
    vaddpd %ymm3, %ymm2, %ymm2       /* ymm2 = C + a*B */
    vmovupd %ymm2, (%r11, %rdx, 8)   /* store back to C */
    add $4, %rdx
    jmp .Lj_vec_loop\@

.Lj_scalar_loop\@:
    cmp %r13, %rdx
    jge .Lj_done\@
    vmovsd (%r10, %rdx, 8), %xmm1
    vmovsd (%r11, %rdx, 8), %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r11, %rdx, 8)
    inc %rdx
    jmp .Lj_scalar_loop\@

.Lj_done\@:
    inc %rcx
    jmp .Lk_loop\@

.Lk_done\@:
    inc %rax
    jmp .Li_loop\@

.Li_done\@:
.endm

mm3:
    /* Prologue: save callee-saved registers and set up stack frame for parameters */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp               /* space for 12 parameters (12*8) */

    /* Save register arguments (first 6) to stack */
    mov %rdi, 0(%rsp)           /* ni */
    mov %rsi, 8(%rsp)           /* nj */
    mov %rdx, 16(%rsp)          /* nk */
    mov %rcx, 24(%rsp)          /* nl */
    mov %r8, 32(%rsp)           /* nm */
    mov %r9, 40(%rsp)           /* E */

    /* Save stack arguments (next 6) to our parameter array.
       At function entry, stack arguments were at 8(%rsp), 16(%rsp), ... relative to original RSP.
       After 6 pushes (48 bytes) and sub $96 (96 bytes), original RSP = current RSP + 144. */
    mov 152(%rsp), %rax         /* A */
    mov %rax, 48(%rsp)
    mov 160(%rsp), %rax         /* B */
    mov %rax, 56(%rsp)
    mov 168(%rsp), %rax         /* F */
    mov %rax, 64(%rsp)
    mov 176(%rsp), %rax         /* C */
    mov %rax, 72(%rsp)
    mov 184(%rsp), %rax         /* D */
    mov %rax, 80(%rsp)
    mov 192(%rsp), %rax         /* G */
    mov %rax, 88(%rsp)

    /* Stack layout (offsets from %rsp):
       0: ni, 8: nj, 16: nk, 24: nl, 32: nm,
       40: E, 48: A, 56: B, 64: F, 72: C, 80: D, 88: G */

    /* 1) E = A * B  (ni x nk) * (nk x nj) -> ni x nj */
    MATMUL 0, 16, 8, 48, 56, 40

    /* 2) F = C * D  (nj x nm) * (nm x nl) -> nj x nl */
    MATMUL 8, 32, 24, 72, 80, 64

    /* 3) G = E * F  (ni x nj) * (nj x nl) -> ni x nl */
    MATMUL 0, 8, 24, 40, 64, 88

    /* Epilogue */
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
