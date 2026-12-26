    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # n -> %rdi, a -> %rsi
    # We process 8 elements (one group) per iteration.
    # Use rax as loop counter (g), compare with n.

    # Early exit if n <= 0 (though n is positive multiple of 8, be safe)
    cmpq    $0, %rdi
    jle     .Ldone

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    # v = a + g (current base pointer in %rsi)
    # Load the 8 elements into ymm0 and ymm1 (later)
    # Actually let's just use scalar loads into registers.
    # But we can use AVX2 vpminq/vpmaxq? No, vpminq is AVX-512.
    # We can use ymm registers to hold the 8 values and shuffle/comparisons.
    # Let's use SSE2/AVX scalar: vmovq to/from xmm registers, vpminsd for 32-bit only.
    # Simplest fix: use scalar with min/max via branchless moves.

    # Load v[0..7]
    vmovq    0(%rsi), %r8
    vmovq    8(%rsi), %r9
    vmovq   16(%rsi), %r10
    vmovq   24(%rsi), %r11
    vmovq   32(%rsi), %r12
    vmovq   40(%rsi), %r13
    vmovq   48(%rsi), %r14
    vmovq   56(%rsi), %r15

    # Network steps
    .macro cmpxchg a, b
        cmpq    %r\b, %r\a
        jle     .Lskip_\a\b
        movq    %r\a, %r\b
        movq    %r\a, %r\a
        # This macro is wrong. Let's do it carefully below.
    .endm

    # Let's just inline the comparisons properly.

    # {0,1}
    cmpq    %r9, %r8
    jle     .L01
    movq    %r8, %r9
.L01:

    # {2,3}
    cmpq    %r11, %r10
    jle     .L23
    movq    %r10, %r11
.L23:

    # {4,5}
    cmpq    %r13, %r12
    jle     .L45
    movq    %r12, %r13
.L45:

    # {6,7}
    cmpq    %r15, %r14
    jle     .L67
    movq    %r14, %r15
.L67:

    # {0,2}
    cmpq    %r10, %r8
    jle     .L02
    movq    %r8, %r10
.L02:

    # {1,3}
    cmpq    %r11, %r9
    jle     .L13
    movq    %r9, %r11
.L13:

    # {4,6}
    cmpq    %r14, %r12
    jle     .L46
    movq    %r12, %r14
.L46:

    # {5,7}
    cmpq    %r15, %r13
    jle     .L57
    movq    %r13, %r15
.L57:

    # {1,2}
    cmpq    %r10, %r9
    jle     .L12
    movq    %r9, %r10
.L12:

    # {5,6}
    cmpq    %r14, %r13
    jle     .L56
    movq    %r13, %r14
.L56:

    # {0,4}
    cmpq    %r12, %r8
    jle     .L04
    movq    %r8, %r12
.L04:

    # {3,7}
    cmpq    %r15, %r11
    jle     .L37
    movq    %r11, %r15
.L37:

    # {1,5}
    cmpq    %r13, %r9
    jle     .L15
    movq    %r9, %r13
.L15:

    # {2,6}
    cmpq    %r14, %r10
    jle     .L26
    movq    %r10, %r14
.L26:

    # {1,4}
    cmpq    %r12, %r9
    jle     .L14
    movq    %r9, %r12
.L14:

    # {3,6}
    cmpq    %r14, %r11
    jle     .L36
    movq    %r11, %r14
.L36:

    # {2,4}
    cmpq    %r12, %r10
    jle     .L24
    movq    %r10, %r12
.L24:

    # {3,5}
    cmpq    %r13, %r11
    jle     .L35
    movq    %r11, %r13
.L35:

    # {3,4}
    cmpq    %r12, %r11
    jle     .L34
    movq    %r11, %r12
.L34:

    # Store back
    vmovq   %r8,   0(%rsi)
    vmovq   %r9,   8(%rsi)
    vmovq   %r10, 16(%rsi)
    vmovq   %r11, 24(%rsi)
    vmovq   %r12, 32(%rsi)
    vmovq   %r13, 40(%rsi)
    vmovq   %r14, 48(%rsi)
    vmovq   %r15, 56(%rsi)

    addq    $64, %rsi
    addq    $8, %rax
    jmp     .Lloop

.Ldone:
    ret
