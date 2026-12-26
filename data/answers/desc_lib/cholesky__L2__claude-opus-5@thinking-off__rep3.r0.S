    .text
    .globl cholesky
    .type cholesky, @function

/* long cholesky(long n, double *A)   -- AVX (no FMA) version */

cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8
    mov     %rsi, %r9
    test    %r8, %r8
    jle     .Mret0

    lea     0(,%r8,8), %r10
    xor     %r11, %r11
    mov     %r9, %r12

.Mouter:
    mov     %r12, %rax
    mov     %r11, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    mov     %rcx, %rdx
    and     $-8, %rdx
    je      .Mdiag_t4
    lea     (%rax,%rdx,8), %rbx
.Mdiag_l8:
    vmovupd 0(%rax), %ymm3
    vmovupd 32(%rax), %ymm4
    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $64, %rax
    cmp     %rbx, %rax
    jb      .Mdiag_l8
.Mdiag_t4:
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rcx, %rdx
    and     $7, %rdx
    cmp     $4, %rdx
    jb      .Mdiag_red
    vmovupd 0(%rax), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rax
    sub     $4, %rdx
.Mdiag_red:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    test    %rdx, %rdx
    je      .Mdiag_done
.Mdiag_l1:
    vmovsd  0(%rax), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rax
    dec     %rdx
    jne     .Mdiag_l1
.Mdiag_done:
    vmovsd  (%r12,%r11,8), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5

    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm5
    jbe     .Mfail
    jp      .Mfail

    vsqrtsd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%r12,%r11,8)
    vmovsd  .MCone(%rip), %xmm7
    vdivsd  %xmm5, %xmm7, %xmm7

    lea     1(%r11), %r13
    cmp     %r8, %r13
    jge     .Mnext_j
    lea     (%r12,%r10), %r14

.Minner:
    mov     %r14, %rax
    mov     %r12, %rbx
    mov     %r11, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    mov     %rcx, %rdx
    and     $-8, %rdx
    je      .Minn_t4
    lea     (%rax,%rdx,8), %r15
.Minn_l8:
    vmovupd 0(%rax), %ymm3
    vmovupd 32(%rax), %ymm4
    vmulpd  0(%rbx), %ymm3, %ymm3
    vmulpd  32(%rbx), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $64, %rax
    add     $64, %rbx
    cmp     %r15, %rax
    jb      .Minn_l8
.Minn_t4:
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rcx, %rdx
    and     $7, %rdx
    cmp     $4, %rdx
    jb      .Minn_red
    vmovupd 0(%rax), %ymm3
    vmulpd  0(%rbx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rax
    add     $32, %rbx
    sub     $4, %rdx
.Minn_red:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    test    %rdx, %rdx
    je      .Minn_done
.Minn_l1:
    vmovsd  0(%rax), %xmm3
    vmulsd  0(%rbx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rax
    add     $8, %rbx
    dec     %rdx
    jne     .Minn_l1
.Minn_done:
    vmovsd  (%r14,%r11,8), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r11,8)

    add     %r10, %r14
    inc     %r13
    cmp     %r8, %r13
    jl      .Minner

.Mnext_j:
    add     %r10, %r12
    inc     %r11
    cmp     %r8, %r11
    jl      .Mouter

.Mret0:
    xor     %eax, %eax
    jmp     .Mepi

.Mfail:
    lea     1(%r11), %rax

.Mepi:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size cholesky, .-cholesky

    .section .rodata
    .align 8
.MCone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
