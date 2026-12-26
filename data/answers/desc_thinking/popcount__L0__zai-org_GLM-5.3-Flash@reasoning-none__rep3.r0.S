# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64:  rdi = n, rsi = a, rdx = counts
#
# For each 64-bit word of a[] computes the number of set bits and stores
# it in the corresponding element of counts[] using a fully vectorized
# SWAR popcount (no POPCNT instruction needed).
#
# Main loop:   AVX2, 4 elements / iteration
# Middle loop: SSE2, 2 elements / iteration
# Tail loop:   scalar, 1 element / iteration
#
# A CPUID/XGETBV test dispatches between the AVX2 path and the pure
# SSE2 path so the code also runs on machines without AVX2.

    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    endbr64
    push    %rbx                    # callee-saved, cpuid clobbers ebx
    push    %rdx                   # keep counts pointer across cpuid

    # ---- runtime dispatch: AVX2 available and YMM state enabled? ----
    mov     $1, %eax
    cpuid
    test    $0x08000000, %ecx      # CPUID.1:ECX.OSXSAVE
    je      .Lnoavx2
    test    $0x10000000, %ecx      # CPUID.1:ECX.AVX
    je      .Lnoavx2
    xor     %ecx, %ecx
    xgetbv                         # XCR0 -> edx:eax
    and     $0x6, %eax             # XCR0.SSE | XCR0.YMM
    cmp     $0x6, %eax
    jne     .Lnoavx2
    mov     $7, %eax
    xor     %ecx, %ecx
    cpuid
    test    $0x20, %ebx            # CPUID.7:EBX.AVX2
    je      .Lnoavx2

    pop     %rdx                   # counts
    pop     %rbx

# ---- AVX2 loop: 4 elements per iteration -------------------------------
# SWAR per 64-bit lane:
#   x = x - ((x >> 1) & 0x5555...)
#   x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
#   x = (x + (x >> 4)) & 0x0f0f...          (byte i = #bits of byte i)
#   x = x + (x>>8) + (x>>16) + (x>>32)      (byte 0 = total)
#   x &= 0xff
.Lavx2:
    cmp     $4, %rdi
    jb      .Lavx2done
    vmovdqu (%rsi), %ymm0
    vpsrlq  $1, %ymm0, %ymm1
    vpand   .Lc55(%rip), %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0
    vpsrlq  $2, %ymm0, %ymm1
    vpand   .Lc33(%rip), %ymm1, %ymm1
    vpand   .Lc33(%rip), %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   .Lc0f(%rip), %ymm0, %ymm0
    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   .Lcff(%rip), %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lavx2

.Lavx2done:
    vzeroupper

# ---- SSE2 loop: 2 elements per iteration (also used as fallback) ------
.Lsse:
    cmp     $2, %rdi
    jb      .Lscalar
    movdqu  (%rsi), %xmm0
    movdqa  %xmm0, %xmm1
    psrlq   $1, %xmm1
    pand    .Lc55(%rip), %xmm1
    psubq   %xmm1, %xmm0
    movdqa  %xmm0, %xmm1
    psrlq   $2, %xmm1
    pand    .Lc33(%rip), %xmm1
    pand    .Lc33(%rip), %xmm0
    paddq   %xmm1, %xmm0
    movdqa  %xmm0, %xmm1
    psrlq   $4, %xmm1
    paddq   %xmm1, %xmm0
    pand    .Lc0f(%rip), %xmm0
    movdqa  %xmm0, %xmm1
    psrlq   $8, %xmm1
    paddq   %xmm1, %xmm0
    movdqa  %xmm0, %xmm1
    psrlq   $16, %xmm1
    paddq   %xmm1, %xmm0
    movdqa  %xmm0, %xmm1
    psrlq   $32, %xmm1
    paddq   %xmm1, %xmm0
    pand    .Lcff(%rip), %xmm0
    movdqu  %xmm0, (%rdx)
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rdi
    jmp     .Lsse

.Lnoavx2:
    pop     %rdx
    pop     %rbx
    jmp     .Lsse

# ---- scalar tail loop: 1 element per iteration ------------------------
.Lscalar:
    test    %rdi, %rdi
    je      .Ldone
    mov     (%rsi), %rax
    mov     %rax, %rcx
    shr     $1, %rcx
    andq    .Lc55(%rip), %rcx
    sub     %rcx, %rax
    mov     %rax, %rcx
    shr     $2, %rcx
    andq    .Lc33(%rip), %rcx
    andq    .Lc33(%rip), %rax
    add     %rcx, %rax
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    andq    .Lc0f(%rip), %rax
    imulq   .Lc01(%rip), %rax
    shr     $56, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rdi
    jmp     .Lscalar

.Ldone:
    ret
    .size   popcount, .-popcount

# ---- constants (each 8-byte value repeated for the vector lanes) ------
    .section .rodata
    .p2align 5
.Lc55:
    .quad   0x5555555555555555, 0x5555555555555555
    .quad   0x5555555555555555, 0x5555555555555555
    .p2align 5
.Lc33:
    .quad   0x3333333333333333, 0x3333333333333333
    .quad   0x3333333333333333, 0x3333333333333333
    .p2align 5
.Lc0f:
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .p2align 5
.Lcff:
    .quad   0x00000000000000ff, 0x00000000000000ff
    .quad   0x00000000000000ff, 0x00000000000000ff
    .p2align 3
.Lc01:
    .quad   0x0101010101010101
