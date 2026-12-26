    .file   "prefix_sum.s"
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # System V x86-64 calling convention:
    #   rdi = n
    #   rsi = a (const long *)
    #   rdx = out (long *)

    # Save callee-saved registers we will use
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          # rbx = n
    mov     %rsi, %r12          # r12 = a
    mov     %rdx, %r13          # r13 = out

    # r14 = running sum
    # r15 = loop counter (i)
    mov     $0, %r14            # s = 0
    mov     $0, %r15            # i = 0

.loop:
    # check if i < n
    cmp     %rbx, %r15
    jge     .done

    # s += a[i]
    mov     (%r12, %r15, 8), %rax
    add     %rax, %r14

    # out[i] = s
    mov     %r14, (%r13, %r15, 8)

    # i++
    add     $1, %r15
    jmp     .loop

.done:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   prefix_sum, .-prefix_sum
    .ident  "GCC: (x86_64) 10.0.0"
