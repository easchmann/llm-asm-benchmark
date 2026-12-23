    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    mov     %rsi, %r10
    and     $-4, %r10            # n rounded down to multiple of 4
    mov     %rsi, %r11
    shl     $3, %r11             # row stride in bytes

    # zero y
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %eax, %eax
.Lzero:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lzero

    test    %rdi, %rdi
    jz      .Ldone

.Lrow:
    # dot = A[i,:] . x
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
    cmp     %r10, %rax
    jae     .Ldot_tail_check
.Ldot_vec:
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Ldot_vec
.Ldot_tail_check:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmp     %rsi, %rax
    jae     .Ldot_done
.Ldot_tail:
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    cmp     %rsi, %rax
    jb      .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9)
    add     $8, %r9

    # y += A[i,:] * dot
    vbroadcastsd %xmm0, %ymm2
    xor     %eax, %eax
    cmp     %r10, %rax
    jae     .Lax_tail_check
.Lax_vec:
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lax_vec
.Lax_tail_check:
    cmp     %rsi, %rax
    jae     .Lax_done
.Lax_tail:
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lax_tail
.Lax_done:
    add     %r11, %rdx
    dec     %rdi
    jnz     .Lrow

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
