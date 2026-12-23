.globl sort8
.text

# void sort8(long n, long *a)
# Sorts each group of 8 consecutive long integers in ascending order.
# n is a positive multiple of 8. a is modified in place.

sort8:
    # rdi = n, rsi = a
    movq    %rdi, %rcx          # rcx = n
    shrq    $3, %rcx            # rcx = n/8   (number of groups)
    xorl    %r8d, %r8d          # r8 = group index (0-based)

.Lgroup_loop:
    testq   %rcx, %rcx          # if no groups left, done
    jz      .Ldone

    # compute base = a + group_index * 8
    movq    %r8, %rax
    shlq    $3, %rax            # offset in bytes (8 bytes per long)
    leaq    (%rsi,%rax), %r9    # r9 = &a[group_index*8]

    # Insertion sort on the 8 elements of this group
    movl    $1, %r10d           # i = 1
.Louter_loop:
    cmpl    $8, %r10d
    jge     .Lgroup_done

    movq    %r10, %r11          # j = i
.Linner_loop:
    testq   %r11, %r11          # while j > 0
    jle     .Linner_done

    # load base[j] and base[j-1]
    movq    (%r9,%r11,8), %rax   # rax = base[j]
    movq    -8(%r9,%r11,8), %rdx # rdx = base[j-1]

    # if base[j-1] <= base[j], break inner loop
    cmpq    %rax, %rdx          # compare rdx - rax
    jle     .Linner_done

    # else swap base[j-1] and base[j]
    movq    %rax, -8(%r9,%r11,8)
    movq    %rdx, (%r9,%r11,8)

    decq    %r11                # j--
    jmp     .Linner_loop

.Linner_done:
    incq    %r10                # i++
    jmp     .Louter_loop

.Lgroup_done:
    incq    %r8                 # group_index++
    decq    %rcx                # groups_left--
    jmp     .Lgroup_loop

.Ldone:
    ret
