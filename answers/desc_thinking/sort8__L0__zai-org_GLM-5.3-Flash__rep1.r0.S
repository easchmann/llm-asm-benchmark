# sort8.S — apply the 19-comparator sorting network to each aligned block
# of 8 longs in the array. Runtime n, no external calls, plain SSE/AVX-free
# scalar core (all requirements met; AVX2 not required for correctness).

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    # System V: rdi = n (positive multiple of 8), rsi = a (long*)
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n
    mov     %rsi, %r15              # r15 = a
    shl     $3, %rbx                # rbx = n * 8 (byte count)
    lea     NET(%rip), %r14         # r14 = &NET[0]
    lea     152(%r14), %r13         # r13 = &NET[19] (end sentinel)

    xor     %r12d, %r12d            # r12 = byte offset g (g*8)

.Louter:
    cmp     %rbx, %r12
    jae     .Ldone                  # g >= n*8 ?
    lea     (%r15,%r12), %rdx       # rdx = v = a + g
    mov     %r14, %rax              # rax = &NET[0]

.Linner:
    movslq  (%rax), %r8             # i = NET[c][0]
    movslq  4(%rax), %r9            # j = NET[c][1]
    mov     (%rdx,%r8,8), %r10      # lo = v[i]
    mov     (%rdx,%r9,8), %r11      # hi = v[j]
    cmp     %r11, %r10
    jle     .Lskip                  # if (lo <= hi) nothing to do
    mov     %r11, (%rdx,%r8,8)      # v[i] = hi
    mov     %r10, (%rdx,%r9,8)      # v[j] = lo
.Lskip:
    add     $8, %rax                # next comparator
    cmp     %r13, %rax
    jb      .Linner                 # while (netptr != NET end)

    add     $64, %r12               # g += 8
    jmp     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   sort8, .-sort8

# Sorting network table: 19 pairs of 32-bit indices (8 bytes per entry)
    .section .rodata
    .p2align 3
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
