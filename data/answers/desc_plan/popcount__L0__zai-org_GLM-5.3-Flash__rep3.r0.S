# void popcount(long n, const unsigned long *a, long *counts)
# AT&T syntax, x86-64 System V, GNU assembler.
# AVX2 SWAR popcount: 4 elements per vector iteration, scalar tail for n & 3.

    .text

# ---- read-only constants ----
    .section .rodata
    .align 8
.Lcm1:          .quad 0x5555555555555555        # 01-bit mask
    .align 8
.Lcm2:          .quad 0x3333333333333333        # 02-bit mask
    .align 8
.Lcm4:          .quad 0x0f0f0f0f0f0f0f0f        # 04-bit mask
    .align 8
.Lcf01:         .quad 0x00ff00ff00ff00ff        # per-16-bit fold mask
    .align 8
.Lcf02:         .quad 0x0000ffff0000ffff        # per-32-bit fold mask
    .align 8
.Lcf03:         .quad 0x00000000ffffffff        # per-64-bit final mask

    .text
    .globl popcount
    .p2align 4
popcount:
    # rdi = n, rsi = a, rdx = counts
    mov    %rdi, %rcx
    shr    $2, %rcx                    # rcx = n >> 2 (vector iterations)

    # ---- load vector constants (once) ----
    lea    .Lcm1(%rip), %rax
    vpbroadcastq (%rax), %ymm8
    lea    .Lcm2(%rip), %rax
    vpbroadcastq (%rax), %ymm9
    lea    .Lcm4(%rip), %rax
    vpbroadcastq (%rax), %ymm10
    lea    .Lcf01(%rip), %rax
    vpbroadcastq (%rax), %ymm11
    lea    .Lcf02(%rip), %rax
    vpbroadcastq (%rax), %ymm12
    lea    .Lcf03(%rip), %rax
    vpbroadcastq (%rax), %ymm13

    # ---- scalar-loop constants (rdi still holds n) ----
    movabs $0x0101010101010101, %r9    # scalar fold constant
    movabs $0x5555555555555555, %r10   # scalar 01-bit mask
    movabs $0x3333333333333333, %r11   # scalar 02-bit mask

    test   %rcx, %rcx
    je     .Ltail

    .p2align 4
.Lmain:
    vmovdqu (%rsi), %ymm0
    # pairs
    vpsrlq $1, %ymm0, %ymm1
    vpand  %ymm8, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0
    # quads
    vpsrlq $2, %ymm0, %ymm1
    vpand  %ymm9, %ymm1, %ymm1
    vpand  %ymm9, %ymm0, %ymm2
    vpaddq %ymm1, %ymm2, %ymm0
    # bytes
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand  %ymm10, %ymm0, %ymm0
    # fold 8 -> 16
    vpand  %ymm11, %ymm0, %ymm1
    vpsrlw $8, %ymm0, %ymm2
    vpand  %ymm11, %ymm2, %ymm2
    vpaddw %ymm2, %ymm1, %ymm0
    # fold 16 -> 32
    vpsrld $16, %ymm0, %ymm1
    vpand  %ymm12, %ymm1, %ymm1
    vpand  %ymm12, %ymm0, %ymm2
    vpaddd %ymm1, %ymm2, %ymm0
    # fold 32 -> 64, kill contaminated high dwords
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand  %ymm13, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    add    $32, %rsi
    add    $32, %rdx
    dec    %rcx
    jne    .Lmain

.Ltail:
    mov    %rdi, %r8                   # rdi still holds n here
    and    $3, %r8
    je     .Ldone
    movabs $0x0f0f0f0f0f0f0f0f, %rdi   # scalar 04-bit mask
    .p2align 4
.Ltail_loop:
    mov    (%rsi), %rax                # v
    # v = v - ((v >> 1) & m1)
    mov    %rax, %rcx
    shr    $1, %rcx
    and    %r10, %rcx
    sub    %rcx, %rax
    # v = (v & m2) + ((v >> 2) & m2)
    mov    %rax, %rcx
    shr    $2, %rcx
    and    %r11, %rcx
    and    %r11, %rax
    add    %rcx, %rax
    # v = (v + (v >> 4)) & m4
    mov    %rax, %rcx
    shr    $4, %rcx
    add    %rcx, %rax
    and    %rdi, %rax
    # total = (v * 0x0101010101010101) >> 56
    imul   %r9, %rax
    shr    $56, %rax
    mov    %rax, (%rdx)
    add    $8, %rsi
    add    $8, %rdx
    dec    %r8
    jne    .Ltail_loop

.Ldone:
    vzeroupper
    ret
