    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp  */

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* m >= 1 and n >= 1 guaranteed, but be safe */
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r10          /* m */
    mov     %rsi, %r11          /* n */
    /* row byte stride = n*8 */
    mov     %r11, %r14
    shl     $3, %r14            /* r14 = n*8 */

/* ---------------- Phase 0: zero y ---------------- */
    vpxor   %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %r11, %rbx
    and     $-4, %rbx           /* n rounded down to multiple of 4 */
.Lzero4:
    cmp     %rbx, %rax
    jge     .Lzero1_init
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1_init:
.Lzero1:
    cmp     %r11, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero1
.Lzero_done:

/* ---------------- Phase 1: tmp[i] = dot(A[i,:], x) ---------------- */
    xor     %r12, %r12          /* i = 0 */
    mov     %rdx, %r13          /* row pointer = A */
.Lrow1:
    cmp     %r10, %r12
    jge     .Lphase2

    vxorpd  %ymm1, %ymm1, %ymm1     /* acc0 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* acc1 */
    xor     %rax, %rax              /* j */

    /* unroll by 8 */
    mov     %r11, %r15
    and     $-8, %r15
.Ldot8:
    cmp     %r15, %rax
    jge     .Ldot4_pre
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd 32(%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd 32(%rcx,%rax,8), %ymm6
    vfmadd231pd_emul1:
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $8, %rax
    jmp     .Ldot8

.Ldot4_pre:
    mov     %r11, %r15
    and     $-4, %r15
.Ldot4:
    cmp     %r15, %rax
    jge     .Ldot_tail_pre
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %rax
    jmp     .Ldot4

.Ldot_tail_pre:
    /* horizontal reduce ymm1 + ymm2 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1      /* xmm1[0] = partial sum */

.Ldot_tail:
    cmp     %r11, %rax
    jge     .Ldot_store
    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    inc     %rax
    jmp     .Ldot_tail

.Ldot_store:
    vmovsd  %xmm1, (%r9,%r12,8)      /* tmp[i] */
    add     %r14, %r13               /* next row */
    inc     %r12
    jmp     .Lrow1

/* ---------------- Phase 2: y += tmp[i] * A[i,:] ---------------- */
.Lphase2:
    xor     %r12, %r12
    mov     %rdx, %r13
.Lrow2:
    cmp     %r10, %r12
    jge     .Ldone

    vbroadcastsd (%r9,%r12,8), %ymm0    /* t = tmp[i] */
    xor     %rax, %rax

    mov     %r11, %r15
    and     $-8, %r15
.Lax8:
    cmp     %r15, %rax
    jge     .Lax4_pre
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd 32(%r13,%rax,8), %ymm2
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd 32(%r8,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm3, (%r8,%rax,8)
    vmovupd %ymm4, 32(%r8,%rax,8)
    add     $8, %rax
    jmp     .Lax8

.Lax4_pre:
    mov     %r11, %r15
    and     $-4, %r15
.Lax4:
    cmp     %r15, %rax
    jge     .Lax_tail
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lax4

.Lax_tail:
    cmp     %r11, %rax
    jge     .Lax_next
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    inc     %rax
    jmp     .Lax_tail

.Lax_next:
    add     %r14, %r13
    inc     %r12
    jmp     .Lrow2

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
