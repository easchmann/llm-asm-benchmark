# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64 ABI, GNU as, AT&T syntax.
#
# Main path (8 elements/iter): AVX2 nibble-table trick with
# vpshufb + vpsadbw; the vpsadbw per-64-bit-lane byte sum is
# exactly the element's popcount.
# AVX2 is verified at runtime (CPUID + XGETBV); if unavailable,
# a pure SWAR scalar fallback (no POPCNT, no SIMD) is used.
#
# Clobbers: rax, rbx(saved), rcx, rdx, r8-r11 (caller-saved).

    .text
    .globl popcount
    .type popcount, @function
    .p2align 4
popcount:
    pushq   %rbx
    pushq   %rdx                      # save counts pointer over CPUID/XGETBV

    # ---- runtime check: is AVX2 actually usable? ----
    movl    $0, %eax                  # max CPUID leaf
    xorl    %ecx, %ecx
    cpuid
    cmpl    $7, %eax
    jb      .Lno_avx2                 # leaf 7 not supported

    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    movl    %ebx, %r10d               # leaf7 feature bits
    movl    $1, %eax
    cpuid
    movl    %ecx, %r11d
    andl    $0x18000000, %r11d        # OSXSAVE(bit27) | AVX(bit28)
    cmpl    $0x18000000, %r11d
    jne     .Lno_avx2
    xorl    %ecx, %ecx
    xgetbv                            # XCR0 -> EDX:EAX (rdx saved above)
    andl    $0x6, %eax                # XMM | YMM state enabled
    cmpl    $0x6, %eax
    jne     .Lno_avx2
    testl   $0x20, %r10d              # leaf7 EBX bit5 = AVX2
    je      .Lno_avx2
    movl    $1, %r9d                  # flag: AVX2 available

.Lno_avx2:
    popq    %rdx
    testl   %r9d, %r9d
    jne     .Lavx2

    # ---------- SWAR scalar fallback (also handles leftovers) ----------
.Lscalar_go:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
.Lscalar_tail:
    testq   %rdi, %rdi
    je      .Ldone
    movq    (%rsi), %rax
    movq    %rax, %r11
    shrq    $1, %r11
    andq    %r8, %r11
    subq    %r11, %rax                # 2-bit pair counts
    movq    %rax, %r11
    shrq    $2, %r11
    andq    %r9, %rax
    andq    %r9, %r11
    addq    %r11, %rax                # 4-bit nibble counts
    movq    %rax, %r11
    shrq    $4, %r11
    addq    %r11, %rax
    andq    %r10, %rax                # byte counts (<= 8)
    movq    %rax, %r11
    shrq    $32, %r11
    addq    %r11, %rax
    movq    %rax, %r11
    shrq    $16, %r11
    addq    %r11, %rax
    movq    %rax, %r11
    shrq    $8, %r11
    addq    %r11, %rax
    andl    $0xff, %eax               # total popcount
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jmp     .Lscalar_tail

.Ldone:
    popq    %rbx
    ret

    # ---------- AVX2 path ----------
.Lavx2:
    leaq    .Ltab(%rip), %rax
    vmovdqu (%rax), %ymm0             # nibble popcount table, both lanes
    movl    $0x0f0f0f0f, %eax
    vmovd   %eax, %xmm1
    vpbroadcastd %xmm1, %ymm1         # 0x0f in every byte (per-byte mask)

    movq    %rdi, %rcx
    shrq    $3, %rcx                  # full 8-element groups
    je      .Lav_res
.Lav_loop:
    vmovdqu (%rsi), %ymm2             # elements i..i+3
    vmovdqu 32(%rsi), %ymm3           # elements i+4..i+7
    vpxor   %ymm6, %ymm6, %ymm6

    # group 0
    vmovdqa %ymm2, %ymm4
    vpsrlw  $4, %ymm2, %ymm5
    vpand   %ymm1, %ymm4, %ymm4       # low nibbles
    vpand   %ymm1, %ymm5, %ymm5       # high nibbles
    vpshufb %ymm4, %ymm0, %ymm4
    vpshufb %ymm5, %ymm0, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4       # per-byte bit counts
    vpsadbw %ymm6, %ymm4, %ymm4       # per-qword sums = popcounts
    vmovdqu %ymm4, (%rdx)

    # group 1
    vmovdqa %ymm3, %ymm2
    vpsrlw  $4, %ymm3, %ymm5
    vpand   %ymm1, %ymm2, %ymm2
    vpand   %ymm1, %ymm5, %ymm5
    vpshufb %ymm2, %ymm0, %ymm2
    vpshufb %ymm5, %ymm0, %ymm5
    vpaddb  %ymm5, %ymm2, %ymm2
    vpsadbw %ymm6, %ymm2, %ymm2
    vmovdqu %ymm2, 32(%rdx)

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jne     .Lav_loop

.Lav_res:
    vzeroupper
    andl    $7, %edi                  # remaining = n mod 8
    cmpq    $4, %rdi
    jb      .Lscalar_go               # 0..3 -> scalar tail

    # one 4-element chunk with 128-bit ops (AVX/SSE2, no over-read)
    vmovdqu (%rsi), %xmm2
    vmovdqa %xmm2, %xmm4
    vpsrlw  $4, %xmm2, %xmm3
    vpand   %xmm1, %xmm4, %xmm4
    vpand   %xmm1, %xmm3, %xmm3
    vpshufb %xmm4, %xmm0, %xmm4
    vpshufb %xmm3, %xmm0, %xmm3
    vpaddb  %xmm3, %xmm4, %xmm4
    vpxor   %xmm3, %xmm3, %xmm3
    vpsadbw %xmm3, %xmm4, %xmm4
    vmovdqu %xmm4, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    andl    $3, %edi
    jmp     .Lscalar_go

    .section .rodata
    .p2align 5
.Ltab:
    # popcount of nibbles 0..15, repeated for each 128-bit lane
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .text
    .size popcount, .-popcount
