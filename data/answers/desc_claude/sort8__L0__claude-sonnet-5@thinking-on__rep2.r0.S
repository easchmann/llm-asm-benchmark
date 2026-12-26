.globl sort8
.text
sort8:
    mov     rdx, rdi            # rdx = n
    lea     rdx, [rsi + rdx*8]  # rdx = end pointer (a + n*8 bytes)
    mov     rax, rsi            # rax = current group pointer

.Lloop:
    cmp     rax, rdx
    jae     .Ldone

    mov     r8,  (rax)
    mov     r9,  8(rax)
    mov     r10, 16(rax)
    mov     r11, 24(rax)
    mov     r12, 32(rax)
    mov     r13, 40(rax)
    mov     r14, 48(rax)
    mov     r15, 56(rax)

    # {0,1}
    cmp     r8, r9
    mov     rcx, r8
    cmovg   r8, r9
    cmovg   r9, rcx
    # {2,3}
    cmp     r10, r11
    mov     rcx, r10
    cmovg   r10, r11
    cmovg   r11, rcx
    # {4,5}
    cmp     r12, r13
    mov     rcx, r12
    cmovg   r12, r13
    cmovg   r13, rcx
    # {6,7}
    cmp     r14, r15
    mov     rcx, r14
    cmovg   r14, r15
    cmovg   r15, rcx
    # {0,2}
    cmp     r8, r10
    mov     rcx, r8
    cmovg   r8, r10
    cmovg   r10, rcx
    # {1,3}
    cmp     r9, r11
    mov     rcx, r9
    cmovg   r9, r11
    cmovg   r11, rcx
    # {4,6}
    cmp     r12, r14
    mov     rcx, r12
    cmovg   r12, r14
    cmovg   r14, rcx
    # {5,7}
    cmp     r13, r15
    mov     rcx, r13
    cmovg   r13, r15
    cmovg   r15, rcx
    # {1,2}
    cmp     r9, r10
    mov     rcx, r9
    cmovg   r9, r10
    cmovg   r10, rcx
    # {5,6}
    cmp     r13, r14
    mov     rcx, r13
    cmovg   r13, r14
    cmovg   r14, rcx
    # {0,4}
    cmp     r8, r12
    mov     rcx, r8
    cmovg   r8, r12
    cmovg   r12, rcx
    # {3,7}
    cmp     r11, r15
    mov     rcx, r11
    cmovg   r11, r15
    cmovg   r15, rcx
    # {1,5}
    cmp     r9, r13
    mov     rcx, r9
    cmovg   r9, r13
    cmovg   r13, rcx
    # {2,6}
    cmp     r10, r14
    mov     rcx, r10
    cmovg   r10, r14
    cmovg   r14, rcx
    # {1,4}
    cmp     r9, r12
    mov     rcx, r9
    cmovg   r9, r12
    cmovg   r12, rcx
    # {3,6}
    cmp     r11, r14
    mov     rcx, r11
    cmovg   r11, r14
    cmovg   r14, rcx
    # {2,4}
    cmp     r10, r12
    mov     rcx, r10
    cmovg   r10, r12
    cmovg   r12, rcx
    # {3,5}
    cmp     r11, r13
    mov     rcx, r11
    cmovg   r11, r13
    cmovg   r13, rcx
    # {3,4}
    cmp     r11, r12
    mov     rcx, r11
    cmovg   r11, r12
    cmovg   r12, rcx

    mov     (rax),  r8
    mov     8(rax),  r9
    mov     16(rax), r10
    mov     24(rax), r11
    mov     32(rax), r12
    mov     40(rax), r13
    mov     48(rax), r14
    mov     56(rax), r15

    add     rax, 64
    jmp     .Lloop

.Ldone:
    ret
