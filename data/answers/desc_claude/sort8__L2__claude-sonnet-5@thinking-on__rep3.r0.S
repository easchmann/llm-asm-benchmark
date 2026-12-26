# sort8.S
# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in a[] in ascending order.
# GNU assembler, AT&T syntax, x86-64 System V ABI.

.text

# ASC_SWAP ra, rb : after execution, ra = min(ra,rb), rb = max(ra,rb)
# Uses %rax as scratch.
.macro ASC_SWAP ra, rb
    mov \ra, %rax
    cmp \rb, %rax
    cmovg \rb, \ra
    cmovg %rax, \rb
.endm

# DESC_SWAP ra, rb : after execution, ra = max(ra,rb), rb = min(ra,rb)
.macro DESC_SWAP ra, rb
    ASC_SWAP \rb, \ra
.endm

.globl sort8
.type sort8,@function
sort8:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rdi, %rcx          # rcx = remaining element count

.Lloop:
    test %rcx, %rcx
    jz .Ldone

    mov   (%rsi), %r8       # a0
    mov  8(%rsi), %r9       # a1
    mov 16(%rsi), %r10      # a2
    mov 24(%rsi), %r11      # a3
    mov 32(%rsi), %rbx      # a4
    mov 40(%rsi), %r12      # a5
    mov 48(%rsi), %r13      # a6
    mov 56(%rsi), %r14      # a7

    # ---- Bitonic sort network for 8 elements ----
    # k = 2
    ASC_SWAP  %r8,  %r9     # (0,1) asc
    DESC_SWAP %r10, %r11    # (2,3) desc
    ASC_SWAP  %rbx, %r12    # (4,5) asc
    DESC_SWAP %r13, %r14    # (6,7) desc

    # k = 4, j = 2
    ASC_SWAP  %r8,  %r10    # (0,2) asc
    ASC_SWAP  %r9,  %r11    # (1,3) asc
    DESC_SWAP %rbx, %r13    # (4,6) desc
    DESC_SWAP %r12, %r14    # (5,7) desc

    # k = 4, j = 1
    ASC_SWAP  %r8,  %r9     # (0,1) asc
    ASC_SWAP  %r10, %r11    # (2,3) asc
    DESC_SWAP %rbx, %r12    # (4,5) desc
    DESC_SWAP %r13, %r14    # (6,7) desc

    # k = 8, j = 4
    ASC_SWAP  %r8,  %rbx    # (0,4) asc
    ASC_SWAP  %r9,  %r12    # (1,5) asc
    ASC_SWAP  %r10, %r13    # (2,6) asc
    ASC_SWAP  %r11, %r14    # (3,7) asc

    # k = 8, j = 2
    ASC_SWAP  %r8,  %r10    # (0,2) asc
    ASC_SWAP  %r9,  %r11    # (1,3) asc
    ASC_SWAP  %rbx, %r13    # (4,6) asc
    ASC_SWAP  %r12, %r14    # (5,7) asc

    # k = 8, j = 1
    ASC_SWAP  %r8,  %r9     # (0,1) asc
    ASC_SWAP  %r10, %r11    # (2,3) asc
    ASC_SWAP  %rbx, %r12    # (4,5) asc
    ASC_SWAP  %r13, %r14    # (6,7) asc
    # ---- end network ----

    mov %r8,   (%rsi)
    mov %r9,  8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %rbx, 32(%rsi)
    mov %r12, 40(%rsi)
    mov %r13, 48(%rsi)
    mov %r14, 56(%rsi)

    add $64, %rsi
    sub $8, %rcx
    jmp .Lloop

.Ldone:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size sort8, .-sort8
