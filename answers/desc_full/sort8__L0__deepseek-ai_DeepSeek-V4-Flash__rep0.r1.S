    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    push %rbx               # save callee-saved register
    xor  %r9, %r9           # g = 0
.Louter:
    lea  (%rsi,%r9,8), %rdx # v = a + g
    lea  .LNET(%rip), %r10  # pointer to NET table
    mov  $19, %r8d          # counter
.Linner:
    mov  (%r10), %eax       # NET[c][0]
    mov  4(%r10), %ecx      # NET[c][1]
    mov  (%rdx,%rax,8), %r11 # lo
    mov  (%rdx,%rcx,8), %rbx # hi
    cmp  %rbx, %r11
    jle  .Lno_swap
    mov  %rbx, (%rdx,%rax,8)
    mov  %r11, (%rdx,%rcx,8)
.Lno_swap:
    add  $8, %r10
    dec  %r8d
    jne  .Linner
    add  $8, %r9
    cmp  %rdi, %r9
    jl   .Louter
    pop  %rbx               # restore callee-saved register
    ret

.section .rodata
.LNET:
    .long 0,1
    .long 2,3
    .long 4,5
    .long 6,7
    .long 0,2
    .long 1,3
    .long 4,6
    .long 5,7
    .long 1,2
    .long 5,6
    .long 0,4
    .long 3,7
    .long 1,5
    .long 2,6
    .long 1,4
    .long 3,6
    .long 2,4
    .long 3,5
    .long 3,4
