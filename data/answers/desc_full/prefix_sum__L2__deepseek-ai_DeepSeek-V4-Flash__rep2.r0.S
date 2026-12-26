    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    xor     %r8, %r8               # running sum
    xor     %ecx, %ecx             # index

    # Handle 8 at a time? Use 4 for simplicity
    mov     %rdi, %r9
    shr     $2, %r9
    test    %r9, %r9
    jz      .Lscalar

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0
    # Prefix within 4 elements:
    vpaddq  %ymm0, %ymm1, %ymm2    # all + carry
    vpsllq  $0, %ymm2, %ymm3       # placeholder
    # Use horizontal prefix:
    vmovdqa %ymm2, %ymm4
    vpshufd $0x39, %ymm4, %ymm5
    vpaddq  %ymm4, %ymm5, %ymm6
    vpshufd $0x0e, %ymm6, %ymm7
    vpaddq  %ymm6, %ymm7, %ymm8    # [p0, p1, p2, p3]

    vmovdqu %ymm8, (%rdx,%rcx,8)
    # Update running sum = p3
    vpextrq $3, %xmm8, %r10
    mov     %r10, %r8
    add     $4, %rcx
    dec     %r9
    jnz     .Lvec

.Lscalar:
    mov     %rdi, %r9
    sub     %rcx, %r9
    test    %r9, %r9
    jz      .Ldone

.Lloop:
    mov     (%rsi,%rcx,8), %rax
    add     %rax, %r8
    mov     %r8, (%rdx,%rcx,8)
    inc     %rcx
    dec     %r9
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret
