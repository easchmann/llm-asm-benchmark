    .text
    .globl sort8
    .type sort8, @function
sort8:
    test    %rdi, %rdi
    jle     done
    shr     $3, %rdi              # number of groups of 8
group:
    mov     $1, %ecx              # i = 1
outer:
    mov     (%rsi,%rcx,8), %rax   # key = a[i]
    lea     -1(%rcx), %rdx        # j = i-1
inner:
    mov     (%rsi,%rdx,8), %r8
    cmp     %rax, %r8
    jle     place                 # a[j] <= key (signed)
    mov     %r8, 8(%rsi,%rdx,8)   # a[j+1] = a[j]
    dec     %rdx
    jns     inner
place:
    mov     %rax, 8(%rsi,%rdx,8)  # a[j+1] = key
    inc     %rcx
    cmp     $8, %rcx
    jl      outer
    add     $64, %rsi
    dec     %rdi
    jnz     group
done:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
