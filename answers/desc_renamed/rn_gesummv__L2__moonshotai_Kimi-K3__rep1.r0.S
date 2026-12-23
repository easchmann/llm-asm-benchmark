    .text
    .globl combo_matvec
    .type combo_matvec,@function
combo_matvec:
    test %rdx, %rdx
    jle .Ldone

    /* ymm2 = a1 in all lanes, ymm3 = b2 in all lanes */
    vmovddup %xmm1, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vmovddup %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    /* out[0:n] = 0 */
    xor %eax, %eax
    mov %rdx, %r11
    shr $2, %r11
    vxorpd %ymm6, %ymm6, %ymm6
    test %r11, %r11
    je .Linit_tail
.Linit_vec:
    vmovupd %ymm6, (%rdi,%rax)
    add $32, %rax
    dec %r11
    jne .Linit_vec
.Linit_tail:
    lea (,%rdx,8), %r11
    cmp %r11, %rax
    jae .Lcolumns
.Linit_scalar:
    vmovsd %xmm6, (%rdi,%rax)
    add $8, %rax
    cmp %r11, %rax
    jb .Linit_scalar

    /* for j: out += (a1*xv[j]) * P(:,j) + (b2*xv[j]) * Q(:,j) */
.Lcolumns:
    xor %r10d, %r10d
.Lcol_loop:
    vmovddup (%r9,%r10,8), %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5
    vmulpd %ymm2, %ymm5, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5

    xor %eax, %eax
    mov %rdx, %r11
    shr $2, %r11
    test %r11, %r11
    je .Lrow_tail
.Lrow_vec:
    vmovupd (%r8,%rax), %ymm6
    vmovupd (%rsi,%rax), %ymm7
    vmulpd %ymm4, %ymm6, %ymm6
    vmulpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd (%rdi,%rax), %ymm8
    vaddpd %ymm8, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi,%rax)
    add $32, %rax
    dec %r11
    jne .Lrow_vec
.Lrow_tail:
    lea (,%rdx,8), %r11
    cmp %r11, %rax
    jae .Lnext_col
.Lrow_scalar:
    vmovsd (%r8,%rax), %xmm6
    vmovsd (%rsi,%rax), %xmm7
    vmulsd %xmm4, %xmm6, %xmm6
    vmulsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd (%rdi,%rax), %xmm8
    vaddsd %xmm8, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi,%rax)
    add $8, %rax
    cmp %r11, %rax
    jb .Lrow_scalar
.Lnext_col:
    add %r11, %r8
    add %r11, %rsi
    inc %r10
    cmp %rdx, %r10
    jb .Lcol_loop

.Ldone:
    vzeroupper
    ret
    .size combo_matvec, .-combo_matvec
    .section .note.GNU-stack,"",@progbits
