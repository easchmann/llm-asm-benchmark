.text
.globl sort8
.type sort8, @function

# void sort8(long n, long *a)
# n in %rdi (count of elements), a in %rsi
# Processes groups of 8 elements using a 19-comparator sorting network.

sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorq %rax, %rax        # byte offset into array, increments by 64 per group
    movq %rdi, %r8          # remaining element count

.loop_groups:
    cmpq $8, %r8
    jl .done

    # Load 8 elements of the group into r9..r15, rbx
    movq   (%rsi,%rax), %r9    # e0
    movq  8(%rsi,%rax), %r10   # e1
    movq 16(%rsi,%rax), %r11   # e2
    movq 24(%rsi,%rax), %r12   # e3
    movq 32(%rsi,%rax), %r13   # e4
    movq 40(%rsi,%rax), %r14   # e5
    movq 48(%rsi,%rax), %r15   # e6
    movq 56(%rsi,%rax), %rbx   # e7

    # ---- Comparator (e0,e1) ----
    movq %r9, %rcx
    movq %r10, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r9
    movq %rdx, %r10
    cmovgq %rdx, %r9
    cmovgq %rcx, %r10

    # ---- Comparator (e2,e3) ----
    movq %r11, %rcx
    movq %r12, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r11
    movq %rdx, %r12
    cmovgq %rdx, %r11
    cmovgq %rcx, %r12

    # ---- Comparator (e4,e5) ----
    movq %r13, %rcx
    movq %r14, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r13
    movq %rdx, %r14
    cmovgq %rdx, %r13
    cmovgq %rcx, %r14

    # ---- Comparator (e6,e7) ----
    movq %r15, %rcx
    movq %rbx, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r15
    movq %rdx, %rbx
    cmovgq %rdx, %r15
    cmovgq %rcx, %rbx

    # ---- Comparator (e0,e2) ----
    movq %r9, %rcx
    movq %r11, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r9
    movq %rdx, %r11
    cmovgq %rdx, %r9
    cmovgq %rcx, %r11

    # ---- Comparator (e1,e3) ----
    movq %r10, %rcx
    movq %r12, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r10
    movq %rdx, %r12
    cmovgq %rdx, %r10
    cmovgq %rcx, %r12

    # ---- Comparator (e4,e6) ----
    movq %r13, %rcx
    movq %r15, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r13
    movq %rdx, %r15
    cmovgq %rdx, %r13
    cmovgq %rcx, %r15

    # ---- Comparator (e5,e7) ----
    movq %r14, %rcx
    movq %rbx, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r14
    movq %rdx, %rbx
    cmovgq %rdx, %r14
    cmovgq %rcx, %rbx

    # ---- Comparator (e1,e2) ----
    movq %r10, %rcx
    movq %r11, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r10
    movq %rdx, %r11
    cmovgq %rdx, %r10
    cmovgq %rcx, %r11

    # ---- Comparator (e5,e6) ----
    movq %r14, %rcx
    movq %r15, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r14
    movq %rdx, %r15
    cmovgq %rdx, %r14
    cmovgq %rcx, %r15

    # ---- Comparator (e0,e4) ----
    movq %r9, %rcx
    movq %r13, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r9
    movq %rdx, %r13
    cmovgq %rdx, %r9
    cmovgq %rcx, %r13

    # ---- Comparator (e3,e7) ----
    movq %r12, %rcx
    movq %rbx, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r12
    movq %rdx, %rbx
    cmovgq %rdx, %r12
    cmovgq %rcx, %rbx

    # ---- Comparator (e1,e5) ----
    movq %r10, %rcx
    movq %r14, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r10
    movq %rdx, %r14
    cmovgq %rdx, %r10
    cmovgq %rcx, %r14

    # ---- Comparator (e2,e6) ----
    movq %r11, %rcx
    movq %r15, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r11
    movq %rdx, %r15
    cmovgq %rdx, %r11
    cmovgq %rcx, %r15

    # ---- Comparator (e1,e4) ----
    movq %r10, %rcx
    movq %r13, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r10
    movq %rdx, %r13
    cmovgq %rdx, %r10
    cmovgq %rcx, %r13

    # ---- Comparator (e3,e6) ----
    movq %r12, %rcx
    movq %r15, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r12
    movq %rdx, %r15
    cmovgq %rdx, %r12
    cmovgq %rcx, %r15

    # ---- Comparator (e2,e4) ----
    movq %r11, %rcx
    movq %r13, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r11
    movq %rdx, %r13
    cmovgq %rdx, %r11
    cmovgq %rcx, %r13

    # ---- Comparator (e3,e5) ----
    movq %r12, %rcx
    movq %r14, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r12
    movq %rdx, %r14
    cmovgq %rdx, %r12
    cmovgq %rcx, %r14

    # ---- Comparator (e3,e4) ----
    movq %r12, %rcx
    movq %r13, %rdx
    cmpq %rdx, %rcx
    movq %rcx, %r12
    movq %rdx, %r13
    cmovgq %rdx, %r12
    cmovgq %rcx, %r13

    # Store sorted 8 elements back
    movq %r9,   (%rsi,%rax)
    movq %r10,  8(%rsi,%rax)
    movq %r11, 16(%rsi,%rax)
    movq %r12, 24(%rsi,%rax)
    movq %r13, 32(%rsi,%rax)
    movq %r14, 40(%rsi,%rax)
    movq %r15, 48(%rsi,%rax)
    movq %rbx, 56(%rsi,%rax)

    addq $64, %rax
    subq $8, %r8
    jmp .loop_groups

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size sort8, .-sort8
