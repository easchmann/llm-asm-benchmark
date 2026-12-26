.text
.globl sort8
sort8:
    # rdi = n, rsi = a
    shrq    $3, %rdi            # number of groups = n / 8

group_loop:
    testq   %rdi, %rdi
    jz      done

    # insertion sort on the 8 elements of the current group
    movq    $1, %rcx            # i = 1

i_loop:
    cmpq    $8, %rcx
    jge     next_group

    movq    (%rsi,%rcx,8), %rax # key = a[i]
    leaq    -1(%rcx), %rdx      # j = i - 1

j_loop:
    testq   %rdx, %rdx
    js      place_key

    movq    (%rsi,%rdx,8), %r8
    cmpq    %rax, %r8
    jle     place_key

    # a[j+1] = a[j]
    movq    %r8, 8(%rsi,%rdx,8)
    decq    %rdx
    jmp     j_loop

place_key:
    movq    %rax, 8(%rsi,%rdx,8)
    incq    %rcx
    jmp     i_loop

next_group:
    addq    $64, %rsi           # move to next group
    decq    %rdi
    jmp     group_loop

done:
    ret
