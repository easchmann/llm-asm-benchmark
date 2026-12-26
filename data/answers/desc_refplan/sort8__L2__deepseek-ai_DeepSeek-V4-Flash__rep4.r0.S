.globl sort8
sort8:
    # rdi = n, rsi = a
    # Convert n to number of groups
    shrq    $3, %rdi            # rdi = n / 8 (number of groups)

.group_loop:
    testq   %rdi, %rdi
    jz      .done

    # Insertion sort for this group of 8 elements
    # rsi points to start of group
    movl    $1, %ecx             # i = 1
.inner_loop:
    cmpl    $8, %ecx             # if i >= 8, group done
    jge     .group_done
    
    movq    (%rsi,%rcx,8), %rax  # key = a[i]
    movl    %ecx, %edx           # j = i
    decl    %edx                 # j = i - 1

.shift_loop:
    testq   %rdx, %rdx
    js      .insert              # if j < 0, insert key
    movq    (%rsi,%rdx,8), %r8   # load a[j]
    cmpq    %rax, %r8            # compare a[j] with key
    jle     .insert              # if a[j] <= key, insert here
    # shift right
    movq    %r8, 8(%rsi,%rdx,8)  # a[j+1] = a[j]
    decq    %rdx                 # j--
    jmp     .shift_loop

.insert:
    movq    %rax, 8(%rsi,%rdx,8) # a[j+1] = key
    incl    %ecx                 # i++
    jmp     .inner_loop

.group_done:
    addq    $64, %rsi            # advance to next group
    decq    %rdi                 # groups left--
    jmp     .group_loop

.done:
    ret
