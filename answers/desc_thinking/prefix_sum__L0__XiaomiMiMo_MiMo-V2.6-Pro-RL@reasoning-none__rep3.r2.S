    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    xorq    %rdx, %rdx          /* s = 0 */
    xorq    %rcx, %rcx          /* i = 0 */

    cmpq    $8, %rdi
    jl      .Lscalar

    vpxor   %ymm0, %ymm0, %ymm0

.Lvloop:
    movq    %rdi, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jl      .Lto_scalar

    vmovdqu 0(%rsi, %rcx, 8), %ymm1

    vpshufd  $0x31, %ymm1, %ymm2
    vpaddq   %ymm2, %ymm1, %ymm1

    vextracti128 $0, %ymm1, %xmm3
    vinserti128  $1, %xmm3, %ymm3, %ymm3
    vpaddq   %ymm3, %ymm1, %ymm1

    vpaddq   %ymm0, %ymm1, %ymm1
    vmovdqu  %ymm1, 0(%rdi, %rcx, 8)

    vextracti128 $1, %ymm1, %xmm3
    vpextrq  $1, %xmm3, %rdx
    vmovq    %rdx, %xmm0
    vpbroadcastq %xmm0, %ymm0

    addq     $4, %rcx
    jmp      .Lvloop

.Lto_scalar:
    jmp      .Lscalar

.Lscalar:
    cmpq     %rdi, %rcx
    jge      .Lend

.Lsloop:
    movq     0(%rsi, %rcx, 8), %r8
    addq     %rdx, %r8
    movq     %r8, 0(%rdi, %rcx, 8)
    movq     %r8, %rdx
    addq     $1, %rcx
    cmpq     %rdi, %rcx
    jl       .Lsloop

.Lend:
    ret

    .section .note.GNU-stack,"",@progbits
