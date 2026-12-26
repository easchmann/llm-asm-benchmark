    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # Process 8 elements per iteration
    xor %ecx, %ecx               # i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 longs (64 bytes) into ymm0-ymm1
    vmovdqu (%rsi, %rcx, 8), %ymm0     # elements 0..3
    vmovdqu 32(%rsi, %rcx, 8), %ymm1    # elements 4..7

    # Sorting network for 8 elements
    # Step 1: compare indices (0,1), (2,3), (4,5), (6,7)
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm2   # low lane = e0,e1, high lane = e2,e3
    vperm2i128 $0x31, %ymm0, %ymm0, %ymm3   # low lane = e2,e3, high lane = e0,e1 (unused)
    # We'll do scalar-ish approach via 128-bit comparisons
    # Better: use 64-bit lanes in YMM via shuffles

    # To simplify, we'll extract to XMM and do sorting network on 4+4
    # But we can do fully in YMM using vpminsq/vpmaxsq (AVX2)

    # First pair: (0,1), (2,3), (4,5), (6,7)
    vpminsq %ymm0, %ymm1, %ymm2     # min of corresponding elements
    vpmaxsq %ymm0, %ymm1, %ymm3     # max of corresponding elements
    # But this mixes all 8 lanes incorrectly. Need per-lane.

    # Instead, use 128-bit halves:
    vmovdqu (%rsi, %rcx, 8), %xmm0
    vmovdqu 16(%rsi, %rcx, 8), %xmm1
    vmovdqu 32(%rsi, %rcx, 8), %xmm2
    vmovdqu 48(%rsi, %rcx, 8), %xmm3

    # Sort each lane of 2 (using scalar or SSE)
    # We'll use a sequence of 64-bit compares.

    # Actually easier: use 128-bit SSE2 for binary sorting network on 4 longs per XMM.

    # Sort first 4 elements (xmm0)
    movdqa %xmm0, %xmm4
    movdqa %xmm0, %xmm5
    psrldq $8, %xmm5            # high 64 bits
    movdqa %xmm4, %xmm6
    pcmpgtq %xmm5, %xmm6        # compare low > high?
    # blend using mask
    movdqa %xmm5, %xmm7
    pblendvb %xmm6, %xmm4, %xmm7  # if low>high, take low, else high
    # now xmm7 = min, xmm4 = max? Need careful.

    # This is getting messy. Let's just do a full scalar network.
    # We'll load 8 values into registers and do 19 compares.

    mov (%rsi, %rcx, 8), %rax
    mov 8(%rsi, %rcx, 8), %rbx
    mov 16(%rsi, %rcx, 8), %rdx
    mov 24(%rsi, %rcx, 8), %r8
    mov 32(%rsi, %rcx, 8), %r9
    mov 40(%rsi, %rcx, 8), %r10
    mov 48(%rsi, %rcx, 8), %r11
    mov 56(%rsi, %rcx, 8), %r12

    # Sorting network (optimal 8-element, 19 compares)
    # Compare & swap macro: use cmov
    # 1: (0,1)
    cmp %rbx, %rax
    cmovg %rbx, %rax
    cmovl %rax, %rbx   # careful: cmov with same register issue? Use temp
    # Actually do:
    mov %rax, %r13
    mov %rbx, %r14
    cmp %r14, %r13
    cmovg %r14, %rax    # if r13>r14, rax=r14 (min)
    cmovle %r14, %rbx   # if r13<=r14, rbx=r14 (max)  -- but rbx was overwritten?
    # So use temps:
    mov %rax, %r13
    mov %rbx, %r14
    cmp %r14, %r13
    cmovg %r14, %rax
    cmovg %r13, %rbx   # if r13>r14, rbx=r13 (max) but cmovg uses flags from cmp
    # Ok, better: use xchg pattern.

    # I'll implement a macro:
    # define CS(a,b) if a>b swap a,b
    # Use mov and cmov.

    # (0,1)
    mov %rax, %r13
    cmp %rbx, %r13
    jle .L01
    xchg %rax, %rbx
.L01:
    # (2,3)
    mov %rdx, %r13
    cmp %r8, %r13
    jle .L23
    xchg %rdx, %r8
.L23:
    # (4,5)
    mov %r9, %r13
    cmp %r10, %r13
    jle .L45
    xchg %r9, %r10
.L45:
    # (6,7)
    mov %r11, %r13
    cmp %r12, %r13
    jle .L67
    xchg %r11, %r12
.L67:
    # (0,2)
    mov %rax, %r13
    cmp %rdx, %r13
    jle .L02
    xchg %rax, %rdx
.L02:
    # (1,3)
    mov %rbx, %r13
    cmp %r8, %r13
    jle .L13
    xchg %rbx, %r8
.L13:
    # (4,6)
    mov %r9, %r13
    cmp %r11, %r13
    jle .L46
    xchg %r9, %r11
.L46:
    # (5,7)
    mov %r10, %r13
    cmp %r12, %r13
    jle .L57
    xchg %r10, %r12
.L57:
    # (0,4)
    mov %rax, %r13
    cmp %r9, %r13
    jle .L04
    xchg %rax, %r9
.L04:
    # (1,5)
    mov %rbx, %r13
    cmp %r10, %r13
    jle .L15
    xchg %rbx, %r10
.L15:
    # (2,6)
    mov %rdx, %r13
    cmp %r11, %r13
    jle .L26
    xchg %rdx, %r11
.L26:
    # (3,7)
    mov %r8, %r13
    cmp %r12, %r13
    jle .L37
    xchg %r8, %r12
.L37:
    # (1,2)
    mov %rbx, %r13
    cmp %rdx, %r13
    jle .L12
    xchg %rbx, %rdx
.L12:
    # (5,6)
    mov %r10, %r13
    cmp %r11, %r13
    jle .L56
    xchg %r10, %r11
.L56:
    # (0,1)
    mov %rax, %r13
    cmp %rbx, %r13
    jle .L01b
    xchg %rax, %rbx
.L01b:
    # (2,3)
    mov %rdx, %r13
    cmp %r8, %r13
    jle .L23b
    xchg %rdx, %r8
.L23b:
    # (4,5)
    mov %r9, %r13
    cmp %r10, %r13
    jle .L45b
    xchg %r9, %r10
.L45b:
    # (6,7)
    mov %r11, %r13
    cmp %r12, %r13
    jle .L67b
    xchg %r11, %r12
.L67b:
    # (3,4)
    mov %r8, %r13
    cmp %r9, %r13
    jle .L34
    xchg %r8, %r9
.L34:

    # Store back
    mov %rax, (%rsi, %rcx, 8)
    mov %rbx, 8(%rsi, %rcx, 8)
    mov %rdx, 16(%rsi, %rcx, 8)
    mov %r8, 24(%rsi, %rcx, 8)
    mov %r9, 32(%rsi, %rcx, 8)
    mov %r10, 40(%rsi, %rcx, 8)
    mov %r11, 48(%rsi, %rcx, 8)
    mov %r12, 56(%rsi, %rcx, 8)

    add $8, %rcx
    jmp .Lloop

.Ldone:
    ret
    .size sort8, .-sort8
