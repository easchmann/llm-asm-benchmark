# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n in %rdi, a in %xmm0, x in %rsi
# Uses AVX (256-bit doubles): 4 doubles per iteration, scalar tail.

    .text
    .globl scal
scal:
    # Broadcast scalar a to all 4 lanes of %ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Number of elements processed in the vector loop: n & ~3
    mov             %rdi, %r8           # r8 = n
    and             $-4, %r8            # r8 = n - (n % 4), vector-loop bound

    xor             %edx, %edx          # rdx = i = 0

    test            %r8, %r8
    jz              .Ltail              # n < 4: no vector work

.Lvec_loop:
    vmulpd          (%rsi,%rdx,8), %ymm0, %ymm1
    vmovupd         %ymm1, (%rsi,%rdx,8)
    add             $4, %rdx
    cmp             %r8, %rdx
    jb              .Lvec_loop

.Ltail:
    # Handle remaining elements (n % 4 of them) one at a time
    cmp             %rdi, %rdx
    jae             .Ldone
    vmulsd          (%rsi,%rdx,8), %xmm0, %xmm1
    vmovsd          %xmm1, (%rsi,%rdx,8)
    inc             %rdx
    jmp             .Ltail

.Ldone:
    vzeroupper                          # avoid SSE/AVX transition penalties
    ret

    .section        .note.GNU-stack,"",@progbits
