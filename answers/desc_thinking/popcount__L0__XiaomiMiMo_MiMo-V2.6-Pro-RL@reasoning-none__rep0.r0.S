.globl popcount

.text
popcount:
    /* Args: n (rdi), a (rsi), counts (rdx) */
    xor     %r8d, %r8d

.vector_entry:
    cmp     $16, %rdi
    jb      .single_entry

    sub     $16, %rdi
    movdqu  (%rsi), %xmm0
    movdqu  16(%rsi), %xmm1
    movdqu  32(%rsi), %xmm2
    movdqu  48(%rsi), %xmm3
    add     $64, %rsi
    add     $128, %rdx

    popcntq %xmm0, %xmm4
    popcntq %xmm0, %xmm4
    popcntq %xmm1, %xmm5
    popcntq %xmm1, %xmm5
    popcntq %xmm2, %xmm6
    popcntq %xmm2, %xmm6
    popcntq %xmm3, %xmm7
    popcntq %xmm3, %xmm7

    psllq   $32, %xmm1
    pxor    %xmm5, %xmm4
    psllq   $32, %xmm3
    pxor    %xmm7, %xmm6

    pshufd  $0x4E, %xmm1, %xmm5
    pshufd  $0x4E, %xmm3, %xmm7
    pxor    %xmm5, %xmm4
    pxor    %xmm7, %xmm6

    pshufd  $0x4E, %xmm4, %xmm5
    pshufd  $0x4E, %xmm6, %xmm7
    packssdw %xmm6, %xmm4
    packssdw %xmm7, %xmm5

    psllw   $12, %xmm4
    psllw   $12, %xmm5
    psrlw   $12, %xmm4
    psrlw   $12, %xmm5

    pshufd  $0x4E, %xmm4, %xmm6
    packuswb %xmm6, %xmm4
    pshufd  $0x4E, %xmm5, %xmm7
    packuswb %xmm7, %xmm5

    punpcklbw %xmm7, %xmm4
    punpcklbw %xmm5, %xmm4

    pshufd  $0x4E, %xmm5, %xmm0
    pshufd  $0x4E, %xmm1, %xmm2
    pxor    %xmm0, %xmm5
    pxor    %xmm2, %xmm1

    pshufd  $0x4E, %xmm5, %xmm7
    pshufd  $0x4E, %xmm1, %xmm3
    pxor    %xmm7, %xmm5
    pxor    %xmm3, %xmm1

    packssdw %xmm1, %xmm5
    psllw   $12, %xmm5
    psrlw   $12, %xmm5

    pshufd  $0x4E, %xmm5, %xmm7
    packuswb %xmm7, %xmm5

    pshufd  $0x4E, %xmm5, %xmm7
    punpcklbw %xmm7, %xmm5

    psllq   $8, %xmm4
    psllq   $8, %xmm5

    mov     %rdi, %r9
    shr     $4, %r9
    and     $15, %r9
    movd    %r9d, %xmm6
    pcmpgtb %xmm6, %xmm4
    pcmpgtb %xmm6, %xmm5

    movdqa  %xmm4, -64(%rdx)
    movdqa  %xmm5, -48(%rdx)

    jmp     .vector_entry

.single_entry:
    test    %rdi, %rdi
    jz      .loop_end

.loop_start:
    movq    (%rsi), %rax
    add     $8, %rsi
    xor     %ecx, %ecx
    mov     %rax, %rdi

.byte_loop:
    mov     %rdi, %r9
    sub     %rcx, %r9
    test    $0xFF, %r9b
    jnz     .byte_end

    shr     $8, %rdi
    inc     %rcx
    cmp     $8, %rcx
    jne     .byte_loop

.byte_end:
    popcnt  %rdi, %r9
    mov     %r9, (%rdx)
    add     $8, %rdx
    dec     %r8
    jnz     .loop_start

.loop_end:
    ret
