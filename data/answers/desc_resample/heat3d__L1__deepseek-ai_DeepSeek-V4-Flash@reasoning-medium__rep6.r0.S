    .section .rodata
.LC0_125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function

.macro UPDATE src, dst
    mov rbx, 1
    L1_\@_i:
        cmp rbx, r12
        jg L1_\@_end_i
        mov rbp, 1
        L1_\@_j:
            cmp rbp, r12
            jg L1_\@_end_j
            mov r8, 1
            L1_\@_k:
                cmp r8, r12
                jg L1_\@_end_k
                // compute index rax = i*n2 + j*n + k
                mov rax, rbx
                imul rax, r11
                mov rdx, rbp
                imul rdx, r10
                add rax, rdx
                add rax, r8

                // load center A[i][j][k]
                movsd xmm0, [\src + rax*8]

                // i+1, i-1
                lea rsi, [rax + r11]
                movsd xmm1, [\src + rsi*8]
                lea rdi, [rax - r11]
                movsd xmm2, [\src + rdi*8]
                subsd xmm1, xmm0
                subsd xmm1, xmm0
                addsd xmm1, xmm2

                // j+1, j-1
                lea rsi, [rax + r10]
                movsd xmm2, [\src + rsi*8]
                lea rdi, [rax - r10]
                movsd xmm3, [\src + rdi*8]
                subsd xmm2, xmm0
                subsd xmm2, xmm0
                addsd xmm2, xmm3

                // k+1, k-1
                lea rsi, [rax + 1]
                movsd xmm3, [\src + rsi*8]
                lea rdi, [rax - 1]
                movsd xmm4, [\src + rdi*8]
                subsd xmm3, xmm0
                subsd xmm3, xmm0
                addsd xmm3, xmm4

                // sum and scale
                addsd xmm1, xmm2
                addsd xmm1, xmm3
                mulsd xmm1, .LC0_125[rip]
                addsd xmm0, xmm1

                // store to dst
                movsd [\dst + rax*8], xmm0

                inc r8
                jmp L1_\@_k
            L1_\@_end_k:
            inc rbp
            jmp L1_\@_j
        L1_\@_end_j:
        inc rbx
        jmp L1_\@_i
    L1_\@_end_i:
.endm

heat3d:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r10, rsi          # n
    mov r13, rdx          # A
    mov r14, rcx          # B
    mov r15, rdi          # tsteps

    # n2 = n * n
    mov rax, r10
    imul rax, r10
    mov r11, rax

    # limit = n - 2
    mov r12, r10
    sub r12, 2

tstep_loop:
    test r15, r15
    jz done

    # B = f(A)
    UPDATE r13, r14

    # A = f(B)
    UPDATE r14, r13

    dec r15
    jmp tstep_loop

done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
    .size heat3d, .-heat3d
