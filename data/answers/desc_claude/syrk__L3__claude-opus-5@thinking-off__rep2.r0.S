    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbp
    mov     %rsp, %rbp
    sub     $64, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, -8(%rbp)

    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm15

    mov     %rdx, %r10
    mov     %rcx, %r11

    lea     0(,%rdi,8), %r12
    lea     0(,%rsi,8), %r13

    xor     %rbx, %rbx
    mov     %r10, %rdi
    mov     %r11, %rsi

.Li_loop:
    lea     1(%rbx), %rcx
    mov     %rdi, %rax
    mov     %rcx, %rdx
    and     $-4, %rdx
    jz      .Lbeta_tail
    lea     (%rax,%rdx,8), %r8
.Lbeta_v:
    vmulpd  (%rax), %ymm15, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    cmp     %r8, %rax
    jb      .Lbeta_v
.Lbeta_tail:
    sub     %rdx, %rcx
    jz      .Lbeta_end
.Lbeta_s:
    vmulsd  (%rax), %xmm15, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lbeta_s
.Lbeta_end:

    xor     %r14, %r14
    mov     %r11, %r15

    lea     1(%rbx), %rcx
    mov     %rcx, %rdx
    and     $1, %rdx
    mov     %rdx, -16(%rbp)
    and     $-2, %rcx
    mov     %rcx, -32(%rbp)
    test    %rcx, %rcx
    jz      .Lj_odd_check

.Lj_pair:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    mov     %rsi, %rax
    mov     %r15, %r8
    lea     (%r15,%r13), %rcx

    mov     %r13, %r9
    and     $-64, %r9
    jz      .Lk_t4_p
    add     %rax, %r9
.Lk8_p:
    vmovupd (%rax), %ymm6
    vmovupd 32(%rax), %ymm7
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vmovupd (%rcx), %ymm10
    vmovupd 32(%rcx), %ymm11
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm7, %ymm9, %ymm4
    vfmadd231pd %ymm6, %ymm10, %ymm3
    vfmadd231pd %ymm7, %ymm11, %ymm5
    add     $64, %rax
    add     $64, %r8
    add     $64, %rcx
    cmp     %r9, %rax
    jb      .Lk8_p

.Lk_t4_p:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    mov     %r13, %rdx
    and     $63, %rdx
    cmp     $32, %rdx
    jb      .Lk_t1_p
    vmovupd (%rax), %ymm6
    vmovupd (%r8), %ymm8
    vmovupd (%rcx), %ymm10
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm6, %ymm10, %ymm3
    add     $32, %rax
    add     $32, %r8
    add     $32, %rcx
    sub     $32, %rdx
.Lk_t1_p:
    test    %rdx, %rdx
    jz      .Lk_red_p
.Lk1_p:
    vmovsd  (%rax), %xmm6
    vmovsd  (%r8), %xmm8
    vmovsd  (%rcx), %xmm10
    vfmadd231sd %xmm6, %xmm8, %xmm2
    vfmadd231sd %xmm6, %xmm10, %xmm3
    add     $8, %rax
    add     $8, %r8
    add     $8, %rcx
    sub     $8, %rdx
    jnz     .Lk1_p

.Lk_red_p:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    lea     (%rdi,%r14,8), %rax
    vmovsd  (%rax), %xmm6
    vfmadd231sd %xmm14, %xmm2, %xmm6
    vmovsd  %xmm6, (%rax)
    vmovsd  8(%rax), %xmm7
    vfmadd231sd %xmm14, %xmm3, %xmm7
    vmovsd  %xmm7, 8(%rax)

    add     $2, %r14
    lea     (%r15,%r13,2), %r15
    cmp     -32(%rbp), %r14
    jb      .Lj_pair

.Lj_odd_check:
    cmpq    $0, -16(%rbp)
    je      .Lj_end

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm4, %ymm4, %ymm4
    mov     %rsi, %rax
    mov     %r15, %r8

    mov     %r13, %r9
    and     $-64, %r9
    jz      .Lk_t4_s
    add     %rax, %r9
.Lk8_s:
    vmovupd (%rax), %ymm6
    vmovupd 32(%rax), %ymm7
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm7, %ymm9, %ymm4
    add     $64, %rax
    add     $64, %r8
    cmp     %r9, %rax
    jb      .Lk8_s

.Lk_t4_s:
    vaddpd  %ymm4, %ymm2, %ymm2
    mov     %r13, %rdx
    and     $63, %rdx
    cmp     $32, %rdx
    jb      .Lk_t1_s
    vmovupd (%rax), %ymm6
    vmovupd (%r8), %ymm8
    vfmadd231pd %ymm6, %ymm8, %ymm2
    add     $32, %rax
    add     $32, %r8
    sub     $32, %rdx
.Lk_t1_s:
    test    %rdx, %rdx
    jz      .Lk_red_s
.Lk1_s:
    vmovsd  (%rax), %xmm6
    vmovsd  (%r8), %xmm8
    vfmadd231sd %xmm6, %xmm8, %xmm2
    add     $8, %rax
    add     $8, %r8
    sub     $8, %rdx
    jnz     .Lk1_s

.Lk_red_s:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    lea     (%rdi,%r14,8), %rax
    vmovsd  (%rax), %xmm6
    vfmadd231sd %xmm14, %xmm2, %xmm6
    vmovsd  %xmm6, (%rax)

.Lj_end:
    add     %r12, %rdi
    add     %r13, %rsi
    inc     %rbx
    cmp     -8(%rbp), %rbx
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret
    .size   syrk, .-syrk
