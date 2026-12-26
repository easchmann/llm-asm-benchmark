    .text
    .globl sort8

# sort8: sorts each group of 8 longs in ascending order
# rdi = n, rsi = a
sort8:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %rbx          # rbx = pointer to current group
    mov %rdi, %rcx          # rcx = number of elements
    shr $3, %rcx            # rcx = number of groups (n/8)

.Lgroup_loop:
    test %rcx, %rcx
    jz .Ldone

    # Insertion sort on 8 elements of group at rbx
    movl $1, %r8d           # i = 1
.Li_loop:
    cmpl $8, %r8d
    jge .Lnext_group

    movq (%rbx,%r8,8), %r9  # key = a[i]
    mov %r8, %r10           # j = i
    dec %r10                # j = i-1

.Lwhile:
    test %r10, %r10
    js .Linsert_done        # if j < 0, done

    movq (%rbx,%r10,8), %r11
    cmp %r9, %r11
    jle .Linsert_done       # if a[j] <= key, done

    movq %r11, 8(%rbx,%r10,8)  # a[j+1] = a[j]
    dec %r10
    jmp .Lwhile

.Linsert_done:
    movq %r9, 8(%rbx,%r10,8)   # a[j+1] = key
    inc %r8
    jmp .Li_loop

.Lnext_group:
    add $64, %rbx           # move to next group (8*8 = 64 bytes)
    dec %rcx
    jmp .Lgroup_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
