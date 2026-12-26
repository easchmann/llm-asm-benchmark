    .text
    .globl sort8
    .type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # n in %rdi, a in %rsi
    # Save callee-saved registers (only %rbp is modified)
    pushq %rbp

    # Compute end pointer: a + n * 8
    movq %rdi, %rax
    shlq $3, %rax            # n * 8
    addq %rsi, %rax          # end pointer

    # %rbp = a (pointer to current group)
    movq %rsi, %rbp

.Lloop:
    cmpq %rax, %rbp          # if rbp >= end, we are done
    jae .Ldone

    # Insertion sort for 8 elements starting at %rbp
    movl $1, %ecx            # i = 1
.Lfor_i:
    cmpl $7, %ecx            # while i <= 7
    jg  .Lnext_group

    # key = a[i]
    movq (%rbp,%rcx,8), %r8

    # j = i - 1  (64-bit)
    leaq -1(%rcx), %r9

.Lwhile:
    testq %r9, %r9           # if j < 0, break
    js  .Linsert
    movq (%rbp,%r9,8), %r10  # a[j]
    cmpq %r8, %r10           # compare a[j] with key
    jle .Linsert             # if a[j] <= key, break
    # a[j+1] = a[j]
    movq %r10, 8(%rbp,%r9,8)
    decq %r9                 # j--
    jmp .Lwhile

.Linsert:
    # a[j+1] = key
    movq %r8, 8(%rbp,%r9,8)

    incl %ecx                # i++
    jmp .Lfor_i

.Lnext_group:
    addq $64, %rbp           # move to next group (8 longs)
    jmp .Lloop

.Ldone:
    popq %rbp
    ret
    .size sort8, .-sort8
