    .text
    .globl sort8
    .type sort8, @function
sort8:
    shrq    $3, %rdi            # number of groups
    jz      done
outer:
    movl    $1, %ecx            # i = 1
inner:
    movq    (%rsi,%rcx,8), %rax # key = a[i]
    movq    %rcx, %rdx          # position j+1
while_loop:
    testq   %rdx, %rdx
    jz      place
    movq    -8(%rsi,%rdx,8), %r8
    cmpq    %rax, %r8           # r8 - key
    jle     place               # a[j] <= key: stop
    movq    %r8, (%rsi,%rdx,8)
    decq    %rdx
    jmp     while_loop
place:
    movq    %rax, (%rsi,%rdx,8)
    incq    %rcx
    cmpq    $8, %rcx
    jb      inner
    addq    $64, %rsi
    decq    %rdi
    jnz     outer
done:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
