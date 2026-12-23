.text
.globl sort8
.type sort8, @function
.p2align 4
sort8:
    # r8 = one-past-the-end pointer
    leaq    (%rsi,%rdi,8), %r8

.Lgroup:
    # Insertion sort of the current 8-element group.
    # rcx = i, the index of the next element to insert.
    movq    $1, %rcx

.Louter:
    cmpq    $8, %rcx
    jge     .Lgroup_done

    # rax = key, rdx = j
    movq    (%rsi,%rcx,8), %rax
    movq    %rcx, %rdx

.Linner:
    testq   %rdx, %rdx
    jle     .Linsert

    # Compare a[j-1] with key using signed 64-bit comparison.
    movq    -8(%rsi,%rdx,8), %r9
    cmpq    %rax, %r9
    jle     .Linsert

    # a[j] = a[j-1]
    movq    %r9, (%rsi,%rdx,8)
    decq    %rdx
    jmp     .Linner

.Linsert:
    movq    %rax, (%rsi,%rdx,8)
    incq    %rcx
    jmp     .Louter

.Lgroup_done:
    addq    $64, %rsi
    cmpq    %r8, %rsi
    jb      .Lgroup
    ret

.size sort8, .-sort8
.section .note.GNU-stack,"",@progbits
