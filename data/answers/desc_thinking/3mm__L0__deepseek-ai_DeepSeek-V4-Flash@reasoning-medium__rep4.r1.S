/* mm3 implementation in x86-64 AT&T syntax */
.text
.globl mm3
mm3:
    push %rbp
    mov  %rsp, %rbp

    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Reserve space for stack locals (pointers) */
    sub  $64, %rsp

    /* Store arguments in stack locals (below the saved registers):
       -48: E
       -56: A
       -64: B
       -72: F
       -80: C
       -88: D
       -96: G
    */
    mov  %r9, -48(%rbp)         /* E */
    mov  16(%rbp), %rax
    mov  %rax, -56(%rbp)        /* A */
    mov  24(%rbp), %rax
    mov  %rax, -64(%rbp)        /* B */
    mov  32(%rbp), %rax
    mov  %rax, -72(%rbp)        /* F */
    mov  40(%rbp), %rax
    mov  %rax, -80(%rbp)        /* C */
    mov  48(%rbp), %rax
    mov  %rax, -88(%rbp)        /* D */
    mov  56(%rbp), %rax
    mov  %rax, -96(%rbp)        /* G */

    /* Move sizes to callee-saved registers */
    mov  %rdi, %r12            /* r12 = ni */
    mov  %rsi, %r13            /* r13 = nj */
    mov  %rdx, %r14            /* r14 = nk */
    mov  %rcx, %r15            /* r15 = nl */
    mov  %r8,  %rbx            /* rbx = nm */

    /* ---------------------------------------------------------
       Compute E = A * B  (ni x nj) = (ni x nk) * (nk x nj)
       --------------------------------------------------------- */
    mov  -64(%rbp), %rdx       /* rdx = B base */
    mov  $0, %r10              /* r10 = i */
.L_E_i:
    cmp  %r12, %r10
    jge  .L_E_done

    /* rsi = A + i*nk*8 */
    mov  -56(%rbp), %rax       /* A base */
    mov  %r10, %r8
    imul %r14, %r8             /* i*nk */
    shl  $3, %r8
    add  %r8, %rax
    mov  %rax, %rsi            /* rsi = A_i_ptr */

    /* rdi = E + i*nj*8 */
    mov  -48(%rbp), %rdi       /* E base */
    mov  %r10, %r8
    imul %r13, %r8             /* i*nj */
    shl  $3, %r8
    add  %r8, %rdi             /* rdi = E_row_ptr */

    /* jb loop */
    mov  $0, %r11              /* r11 = jb */
.L_E_jb:
    cmp  %r13, %r11
    jge  .L_E_next_i

    /* check if jb+4 <= nj */
    lea  4(%r11), %rcx
    cmp  %r13, %rcx
    jg   .L_E_scalar           /* tail if < 4 remaining */

    /* vector block */
    vxorpd %ymm0, %ymm0, %ymm0
    mov  $0, %rcx              /* rcx = k */
.L_E_vk:
    cmp  %r14, %rcx
    jge  .L_E_vk_end

    /* r8 = B + (k*nj + jb)*8 */
    mov  %rcx, %r8
    imul %r13, %r8             /* k*nj */
    add  %r11, %r8             /* + jb */
    shl  $3, %r8
    add  %rdx, %r8             /* + B base */

    vmovupd (%r8), %ymm1
    vbroadcastsd (%rsi, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    inc  %rcx
    jmp  .L_E_vk
.L_E_vk_end:
    vmovupd %ymm0, (%rdi, %r11, 8)
    add  $4, %r11
    jmp  .L_E_jb

.L_E_scalar:
    /* scalar tail : j from r11 to nj-1 */
    mov  %r11, %r8             /* r8 = j */
.L_E_sj:
    cmp  %r13, %r8
    jge  .L_E_next_i

    vxorpd %xmm0, %xmm0, %xmm0
    mov  $0, %rcx              /* k = 0 */
.L_E_sk:
    cmp  %r14, %rcx
    jge  .L_E_sj_end

    /* rax = B + (k*nj + j)*8 */
    mov  %rcx, %rax
    imul %r13, %rax
    add  %r8, %rax
    shl  $3, %rax
    add  %rdx, %rax

    vmovsd (%rsi, %rcx, 8), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    inc  %rcx
    jmp  .L_E_sk
.L_E_sj_end:
    vmovsd %xmm0, (%rdi, %r8, 8)
    inc  %r8
    jmp  .L_E_sj

.L_E_next_i:
    inc  %r10
    jmp  .L_E_i
.L_E_done:

    /* ---------------------------------------------------------
       Compute F = C * D  (nj x nl) = (nj x nm) * (nm x nl)
       --------------------------------------------------------- */
    mov  -88(%rbp), %rdx       /* rdx = D base */
    mov  $0, %r10              /* i = 0 */
.L_F_i:
    cmp  %r13, %r10            /* i < nj */
    jge  .L_F_done

    /* rsi = C + i*nm*8 */
    mov  -80(%rbp), %rax       /* C base */
    mov  %r10, %r8
    imul %rbx, %r8             /* i*nm */
    shl  $3, %r8
    add  %r8, %rax
    mov  %rax, %rsi            /* rsi = C_i_ptr */

    /* rdi = F + i*nl*8 */
    mov  -72(%rbp), %rdi       /* F base */
    mov  %r10, %r8
    imul %r15, %r8             /* i*nl */
    shl  $3, %r8
    add  %r8, %rdi             /* rdi = F_row_ptr */

    /* jb loop over nl */
    mov  $0, %r11
.L_F_jb:
    cmp  %r15, %r11
    jge  .L_F_next_i

    lea  4(%r11), %rcx
    cmp  %r15, %rcx
    jg   .L_F_scalar

    /* vector block */
    vxorpd %ymm0, %ymm0, %ymm0
    mov  $0, %rcx
.L_F_vk:
    cmp  %rbx, %rcx
    jge  .L_F_vk_end

    /* r8 = D + (k*nl + jb)*8 */
    mov  %rcx, %r8
    imul %r15, %r8             /* k*nl */
    add  %r11, %r8             /* + jb */
    shl  $3, %r8
    add  %rdx, %r8             /* + D base */

    vmovupd (%r8), %ymm1
    vbroadcastsd (%rsi, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    inc  %rcx
    jmp  .L_F_vk
.L_F_vk_end:
    vmovupd %ymm0, (%rdi, %r11, 8)
    add  $4, %r11
    jmp  .L_F_jb

.L_F_scalar:
    mov  %r11, %r8             /* j */
.L_F_sj:
    cmp  %r15, %r8
    jge  .L_F_next_i

    vxorpd %xmm0, %xmm0, %xmm0
    mov  $0, %rcx              /* k = 0 */
.L_F_sk:
    cmp  %rbx, %rcx
    jge  .L_F_sj_end

    /* rax = D + (k*nl + j)*8 */
    mov  %rcx, %rax
    imul %r15, %rax
    add  %r8, %rax
    shl  $3, %rax
    add  %rdx, %rax

    vmovsd (%rsi, %rcx, 8), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    inc  %rcx
    jmp  .L_F_sk
.L_F_sj_end:
    vmovsd %xmm0, (%rdi, %r8, 8)
    inc  %r8
    jmp  .L_F_sj

.L_F_next_i:
    inc  %r10
    jmp  .L_F_i
.L_F_done:

    /* ---------------------------------------------------------
       Compute G = E * F  (ni x nl) = (ni x nj) * (nj x nl)
       --------------------------------------------------------- */
    mov  -72(%rbp), %rdx       /* rdx = F base */
    mov  $0, %r10              /* i = 0 */
.L_G_i:
    cmp  %r12, %r10            /* i < ni */
    jge  .L_G_done

    /* rsi = E + i*nj*8 */
    mov  -48(%rbp), %rax       /* E base */
    mov  %r10, %r8
    imul %r13, %r8             /* i*nj */
    shl  $3, %r8
    add  %r8, %rax
    mov  %rax, %rsi            /* rsi = E_i_ptr */

    /* rdi = G + i*nl*8 */
    mov  -96(%rbp), %rdi       /* G base */
    mov  %r10, %r8
    imul %r15, %r8             /* i*nl */
    shl  $3, %r8
    add  %r8, %rdi             /* rdi = G_row_ptr */

    /* jb loop over nl */
    mov  $0, %r11
.L_G_jb:
    cmp  %r15, %r11
    jge  .L_G_next_i

    lea  4(%r11), %rcx
    cmp  %r15, %rcx
    jg   .L_G_scalar

    /* vector block */
    vxorpd %ymm0, %ymm0, %ymm0
    mov  $0, %rcx              /* k = 0 */
.L_G_vk:
    cmp  %r13, %rcx            /* k < nj */
    jge  .L_G_vk_end

    /* r8 = F + (k*nl + jb)*8 */
    mov  %rcx, %r8
    imul %r15, %r8             /* k*nl */
    add  %r11, %r8             /* + jb */
    shl  $3, %r8
    add  %rdx, %r8             /* + F base */

    vmovupd (%r8), %ymm1
    vbroadcastsd (%rsi, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    inc  %rcx
    jmp  .L_G_vk
.L_G_vk_end:
    vmovupd %ymm0, (%rdi, %r11, 8)
    add  $4, %r11
    jmp  .L_G_jb

.L_G_scalar:
    mov  %r11, %r8             /* j */
.L_G_sj:
    cmp  %r15, %r8
    jge  .L_G_next_i

    vxorpd %xmm0, %xmm0, %xmm0
    mov  $0, %rcx              /* k = 0 */
.L_G_sk:
    cmp  %r13, %rcx
    jge  .L_G_sj_end

    /* rax = F + (k*nl + j)*8 */
    mov  %rcx, %rax
    imul %r15, %rax
    add  %r8, %rax
    shl  $3, %rax
    add  %rdx, %rax

    vmovsd (%rsi, %rcx, 8), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    inc  %rcx
    jmp  .L_G_sk
.L_G_sj_end:
    vmovsd %xmm0, (%rdi, %r8, 8)
    inc  %r8
    jmp  .L_G_sj

.L_G_next_i:
    inc  %r10
    jmp  .L_G_i
.L_G_done:

    vzeroupper
    add  $64, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
