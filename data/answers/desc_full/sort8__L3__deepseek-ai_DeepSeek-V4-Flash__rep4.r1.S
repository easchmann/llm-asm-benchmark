    .text
    .globl sort8

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
    # Save callee-saved regs
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rbx = pointer to current group
    mov %rsi, %rbx
    # rcx = number of groups (n/8)
    mov %rdi, %rcx
    shr $3, %rcx          # divide by 8

.Lgroup_loop:
    test %rcx, %rcx
    jz .Ldone

    # Insertion sort on rbx[0..7] (8 longs)
    movl $1, %r8d          # i = 1
.Li_loop:
    cmpl $8, %r8d
    jge .Lnext_group

    # key = a[i]
    movq (%rbx,%r8,8), %r9

    # j = i-1
    mov %r8, %r10
    dec %r10

.Lwhile:
    # if j < 0, done
    test %r10, %r10
    js .Linsert_done

    # load a[j]
    movq (%rbx,%r10,8), %r11
    # if a[j] <= key, done
    cmp %r9, %r11
    jle .Linsert_done

    # shift a[j] to a[j+1]
    movq %r11, 8(%rbx,%r10,8)
    dec %r10
    jmp .Lwhile

.Linsert_done:
    # store key at a[j+1]
    movq %r9, 8(%rbx,%r10,8)

    inc %r8
    jmp .Li_loop

.Lnext_group:
    add $64, %rbx           # next group (8*8=64 bytes)
    dec %rcx
    jmp .Lgroup_loop

.Ldone:
    # restore callee-saved regs
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
