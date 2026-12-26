# x86-64 AT&T syntax, GNU assembler, System V ABI
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv

.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl lu
.type lu, @function
lu:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi        # n
    mov r13, rsi        # A
    mov r14, rdx        # ipiv
    xor r15, r15        # info = 0

    xor rbx, rbx        # k = 0
.Lk_loop:
    cmp rbx, r12
    jge .Ldone

    mov rbp, rbx        # p = k
    lea rax, [rbx+1]    # i = k+1
.Lpivot_loop:
    cmp rax, r12
    jge .Lpivot_done
    mov rcx, rax
    imul rcx, r12
    add rcx, rbx         # idx = i*n+k
    movsd xmm0, [r13+rcx*8]
    mov rdx, rbp
    imul rdx, r12
    add rdx, rbx         # idx = p*n+k
    movsd xmm1, [r13+rdx*8]
    andpd xmm0, [abs_mask]
    andpd xmm1, [abs_mask]
    comisd xmm0, xmm1
    jbe .Lno_update
    mov rbp, rax
.Lno_update:
    inc rax
    jmp .Lpivot_loop
.Lpivot_done:

    mov [r14+rbx*8], rbp     # ipiv[k] = p

    mov rdx, rbp
    imul rdx, r12
    add rdx, rbx              # idx = p*n+k
    movsd xmm0, [r13+rdx*8]
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    jp .Lnonzero_case
    je .Lzero_case
.Lnonzero_case:
    cmp rbp, rbx
    je .Lskip_swap
    mov rax, rbx
    imul rax, r12             # k*n
    mov rcx, rbp
    imul rcx, r12             # p*n
    xor rdx, rdx              # j = 0
.Lswap_loop:
    cmp rdx, r12
    jge .Lskip_swap
    lea rsi, [rax+rdx]
    lea rdi, [rcx+rdx]
    movsd xmm2, [r13+rsi*8]
    movsd xmm3, [r13+rdi*8]
    movsd [r13+rsi*8], xmm3
    movsd [r13+rdi*8], xmm2
    inc rdx
    jmp .Lswap_loop
.Lskip_swap:
    mov rax, rbx
    imul rax, r12
    add rax, rbx              # idx = k*n+k
    movsd xmm2, [r13+rax*8]   # pivot value
    lea r8, [rbx+1]           # i = k+1
.Lscale_loop:
    cmp r8, r12
    jge .Lscale_done
    mov rax, r8
    imul rax, r12
    add rax, rbx              # idx = i*n+k
    movsd xmm0, [r13+rax*8]
    divsd xmm0, xmm2
    movsd [r13+rax*8], xmm0
    inc r8
    jmp .Lscale_loop
.Lscale_done:
    jmp .Lelim
.Lzero_case:
    cmp r15, 0
    jne .Lelim
    lea r15, [rbx+1]
.Lelim:
    lea r8, [rbx+1]           # i = k+1
.Lelim_i_loop:
    cmp r8, r12
    jge .Lelim_i_done
    mov rax, r8
    imul rax, r12
    add rax, rbx              # idx = i*n+k
    movsd xmm3, [r13+rax*8]   # aik multiplier
    mov rax, r8
    imul rax, r12             # i*n
    mov r9, rbx
    imul r9, r12              # k*n
    lea r10, [rbx+1]          # j = k+1
.Lelim_j_loop:
    cmp r10, r12
    jge .Lelim_j_done
    lea r11, [rax+r10]        # idx = i*n+j
    lea rdx, [r9+r10]         # idx = k*n+j
    movsd xmm0, [r13+r11*8]
    movsd xmm1, [r13+rdx*8]
    mulsd xmm1, xmm3
    subsd xmm0, xmm1
    movsd [r13+r11*8], xmm0
    inc r10
    jmp .Lelim_j_loop
.Lelim_j_done:
    inc r8
    jmp .Lelim_i_loop
.Lelim_i_done:

    inc rbx
    jmp .Lk_loop

.Ldone:
    mov rax, r15
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size lu, .-lu
