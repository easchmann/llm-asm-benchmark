    .section .rodata
.balign 8
NET:
    .int 0, 1
    .int 2, 3
    .int 4, 5
    .int 6, 7
    .int 0, 2
    .int 1, 3
    .int 4, 6
    .int 5, 7
    .int 1, 2
    .int 5, 6
    .int 0, 4
    .int 3, 7
    .int 1, 5
    .int 2, 6
    .int 1, 4
    .int 3, 6
    .int 2, 4
    .int 3, 5
    .int 3, 4

.text
.globl sort8
sort8:
    pushq %rbx
    lea NET(%rip), %rbx
    xor %r8, %r8                # g = 0
.Lloop_groups:
    cmp %rdi, %r8
    jge .Ldone
    lea (%rsi, %r8, 8), %r9     # v = a + g
    xor %ecx, %ecx              # c = 0
.Lloop_stages:
    movq (%rbx, %rcx, 8), %rax  # packed indices (low = i, high = j)
    mov %eax, %edx              # i
    shr $32, %rax               # j
    mov %rax, %r10              # j index
    mov (%r9, %rdx, 8), %r11    # lo = v[i]
    mov (%r9, %r10, 8), %rax    # hi = v[j]
    cmp %rax, %r11
    jle .Lno_swap
    mov %rax, (%r9, %rdx, 8)    # v[i] = hi
    mov %r11, (%r9, %r10, 8)    # v[j] = lo
.Lno_swap:
    inc %ecx
    cmp $19, %ecx
    jl .Lloop_stages
    add $8, %r8
    jmp .Lloop_groups
.Ldone:
    popq %rbx
    ret
