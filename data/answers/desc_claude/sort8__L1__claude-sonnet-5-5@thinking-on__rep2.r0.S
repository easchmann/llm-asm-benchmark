    .text
    .globl sort8
    .type sort8, @function
sort8:
    shr     $3, %rdi
    jz      done
group:
    mov     $1, %ecx
outer:
    mov     (%rsi,%rcx,8), %rax
    mov     %rcx, %rdx
inner:
    test    %rdx, %rdx
    jz      place
    mov     -8(%rsi,%rdx,8), %r8
    cmp     %rax, %r8
    jle     place
    mov     %r8, (%rsi,%rdx,8)
    dec     %rdx
    jmp     inner
place:
    mov     %rax, (%rsi,%rdx,8)
    inc     %rcx
    cmp     $8, %rcx
    jb      outer
    add     $64, %rsi
    dec     %rdi
    jnz     group
done:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
