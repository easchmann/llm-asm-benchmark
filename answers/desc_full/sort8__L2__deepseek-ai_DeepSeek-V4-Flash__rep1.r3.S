.globl sort8
.type sort8, @function

.text
sort8:
    # rdi = n, rsi = a
    # n is positive multiple of 8
    xor %ecx, %ecx                  # offset in elements (use caller-saved rcx)
    mov %rsi, %r8                   # save a pointer (caller-saved)
    mov %rdi, %r9                   # save n (caller-saved)

.Louter:
    cmp %r9, %rcx
    jge .Ldone

    # Load 8 longs into caller-saved registers r10-r11, rax, rdx, etc.
    # We'll use: r10,r11,rax,rdx,rsi,rdi,rbx,rbp? No, avoid callee-saved.
    # Better: use r10,r11 and stack for the rest, but easier: use xmm for storage.
    # Actually, let's use only a few registers and store/load from stack if needed.
    # Since we only need 6 extra registers besides rcx/rsi/rdi, we can use:
    # r10, r11, rax, rdx, rsi, rdi (rsi/rdi we save before).
    # We have rsi=original a pointer, rdi=n. Save them first.

    # Move arguments to safe registers:
    mov %r8, %rsi                   # a pointer
    mov %r9, %rdi                   # n

    # Load 8 values into caller-saved registers: we have rsi,rdi,rcx used.
    # Use: r10, r11, rax, rdx, rsi, rdi, rcx? But rcx is our loop offset.
    # We'll use: r10, r11, rax, rdx, rsi, rdi, and one value on stack? 
    # Actually, we can use 8 registers if we use both caller and callee? No.
    # Simpler: use SSE/AVX registers. But requirement allows SSE/AVX/AVX2.
    # Let's use AVX instructions to sort 8 longs at once with min/max operations.
    # That is much less code and avoids register pressure.

    # Use AVX2: load 4 longs into ymm0 and next 4 into ymm1, then sort.
    # But sorting 8 numbers with min/max needs many shuffles. Alternatively,
    # we can use a sorting network with 8 registers but we only have 6 scratch.
    # However, we can push/pop callee-saved registers we need. Let's do that.

    # Use callee-saved registers but save them at function start and restore at end.
    # This is standard. So we'll save r12-r15 at start, use them, and restore before ret.

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # Now we have rbx,rbp,r12-r15 available (callee-saved, but we save them)
    # We also have rax,rdx,rsi,rdi,rcx,r8-r11 as caller-saved.

    # Use: r8-r11 for some values, rbx,rbp,r12,r13 for others.
    # But this is getting complicated. Let's just do straightforward with push/pop.

    # Actually, the error was that I used r12-r15 without saving. So I will save them.

    # Save callee-saved registers:
    push %r12
    push %r13
    push %r14
    push %r15

    # Use r12-r15 as 4 of the 8 values, and use r8-r11 as the other 4.
    # We have rcx as loop counter, but we can use rbp for that after saving rbp.

    # Save rbp and use it for loop counter.
    push %rbp
    mov %rcx, %rbp                  # loop offset

.Lloop:
    cmp %rdi, %rbp
    jge .Lrestore

    # Load values:
    movq (%rsi,%rbp,8), %r8
    movq 8(%rsi,%rbp,8), %r9
    movq 16(%rsi,%rbp,8), %r10
    movq 24(%rsi,%rbp,8), %r11
    movq 32(%rsi,%rbp,8), %r12
    movq 40(%rsi,%rbp,8), %r13
    movq 48(%rsi,%rbp,8), %r14
    movq 56(%rsi,%rbp,8), %r15

    # Sorting network using rax, rdx as temps
    # ... (same as before but with these registers)

    # (0,1) r8,r9
    mov %r8, %rax
    mov %r9, %rdx
    cmp %r9, %r8
    cmovg %rdx, %r8
    cmovg %rax, %r9

    # (2,3) r10,r11
    mov %r10, %rax
    mov %r11, %rdx
    cmp %r11, %r10
    cmovg %rdx, %r10
    cmovg %rax, %r11

    # (4,5) r12,r13
    mov %r12, %rax
    mov %r13, %rdx
    cmp %r13, %r12
    cmovg %rdx, %r12
    cmovg %rax, %r13

    # (6,7) r14,r15
    mov %r14, %rax
    mov %r15, %rdx
    cmp %r15, %r14
    cmovg %rdx, %r14
    cmovg %rax, %r15

    # (0,2) r8,r10
    mov %r8, %rax
    mov %r10, %rdx
    cmp %r10, %r8
    cmovg %rdx, %r8
    cmovg %rax, %r10

    # (1,3) r9,r11
    mov %r9, %rax
    mov %r11, %rdx
    cmp %r11, %r9
    cmovg %rdx, %r9
    cmovg %rax, %r11

    # (4,6) r12,r14
    mov %r12, %rax
    mov %r14, %rdx
    cmp %r14, %r12
    cmovg %rdx, %r12
    cmovg %rax, %r14

    # (5,7) r13,r15
    mov %r13, %rax
    mov %r15, %rdx
    cmp %r15, %r13
    cmovg %rdx, %r13
    cmovg %rax, %r15

    # (1,2) r9,r10
    mov %r9, %rax
    mov %r10, %rdx
    cmp %r10, %r9
    cmovg %rdx, %r9
    cmovg %rax, %r10

    # (5,6) r13,r14
    mov %r13, %rax
    mov %r14, %rdx
    cmp %r14, %r13
    cmovg %rdx, %r13
    cmovg %rax, %r14

    # (0,4) r8,r12
    mov %r8, %rax
    mov %r12, %rdx
    cmp %r12, %r8
    cmovg %rdx, %r8
    cmovg %rax, %r12

    # (1,5) r9,r13
    mov %r9, %rax
    mov %r13, %rdx
    cmp %r13, %r9
    cmovg %rdx, %r9
    cmovg %rax, %r13

    # (2,6) r10,r14
    mov %r10, %rax
    mov %r14, %rdx
    cmp %r14, %r10
    cmovg %rdx, %r10
    cmovg %rax, %r14

    # (3,7) r11,r15
    mov %r11, %rax
    mov %r15, %rdx
    cmp %r15, %r11
    cmovg %rdx, %r11
    cmovg %rax, %r15

    # (2,4) r10,r12
    mov %r10, %rax
    mov %r12, %rdx
    cmp %r12, %r10
    cmovg %rdx, %r10
    cmovg %rax, %r12

    # (3,5) r11,r13
    mov %r11, %rax
    mov %r13, %rdx
    cmp %r13, %r11
    cmovg %rdx, %r11
    cmovg %rax, %r13

    # (1,2) again r9,r10
    mov %r9, %rax
    mov %r10, %rdx
    cmp %r10, %r9
    cmovg %rdx, %r9
    cmovg %rax, %r10

    # (3,4) r11,r12
    mov %r11, %rax
    mov %r12, %rdx
    cmp %r12, %r11
    cmovg %rdx, %r11
    cmovg %rax, %r12

    # (5,6) again r13,r14
    mov %r13, %rax
    mov %r14, %rdx
    cmp %r14, %r13
    cmovg %rdx, %r13
    cmovg %rax, %r14

    # Store back
    movq %r8, (%rsi,%rbp,8)
    movq %r9, 8(%rsi,%rbp,8)
    movq %r10, 16(%rsi,%rbp,8)
    movq %r11, 24(%rsi,%rbp,8)
    movq %r12, 32(%rsi,%rbp,8)
    movq %r13, 40(%rsi,%rbp,8)
    movq %r14, 48(%rsi,%rbp,8)
    movq %r15, 56(%rsi,%rbp,8)

    add $8, %rbp
    jmp .Lloop

.Lrestore:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12

.Ldone:
    ret
.size sort8, .-sort8
