    .text
    .globl sort8
    .type sort8, @function
sort8:
    test    %rdi, %rdi
    jle     done
group:
    mov     $1, %ecx
outer:
    mov     (%rsi,%rcx,8), %rax      # key = p[i]
    mov     %rcx, %rdx               # position j+1
inner:
    test    %rdx, %rdx
    jz      place
    mov     -8(%rsi,%rdx,8), %r8     # p[j]
    cmp     %rax, %r8
    jle     place                    # p[j] <= key (signed) -> stop
    mov     %r8, (%rsi,%rdx,8)       # shift up
    dec     %rdx
    jmp     inner
place:
    mov     %rax, (%rsi,%rdx,8)
    inc     %rcx
    cmp     $8, %rcx
    jl      outer
    add     $64, %rsi
    sub     $8, %rdi
    jg      group
done:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
