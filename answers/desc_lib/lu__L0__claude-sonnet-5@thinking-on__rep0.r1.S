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
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # n
    mov %rsi, %r13        # A
    mov %rdx, %r14        # ipiv
    xor %r15, %r15        # info = 0

    xor %rbx, %rbx        # k = 0
.Lk_loop:
    cmp %r12, %rbx
    jge .Ldone

    mov %rbx, %rbp        # p = k
    lea 1(%rbx), %rax     # i = k+1
.Lpivot_loop:
    cmp %r12, %rax
    jge .Lpivot_done
    mov %rax, %rcx
    imul %r12, %rcx
    add %rbx, %rcx         # idx = i*n+k
    movsd (%r13,%rcx,8), %xmm0
    mov %rbp, %rdx
    imul %r12, %rdx
    add %rbx, %rdx         # idx = p*n+k
    movsd (%r13,%rdx,8), %xmm1
    andpd abs_mask(%rip), %xmm0
    andpd abs_mask(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lno_update
    mov %rax, %rbp
.Lno_update:
    inc %rax
    jmp .Lpivot_loop
.Lpivot_done:

    mov %rbp, (%r14,%rbx,8)     # ipiv[k] = p

    mov %rbp, %rdx
    imul %r12, %rdx
    add %rbx, %rdx              # idx = p*n+k
    movsd (%r13,%rdx,8), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lnonzero_case
    je .Lzero_case
.Lnonzero_case:
    cmp %rbx, %rbp
    je .Lskip_swap
    mov %rbx, %rax
    imul %r12, %rax             # k*n
    mov %rbp, %rcx
    imul %r12, %rcx             # p*n
    xor %rdx, %rdx              # j = 0
.Lswap_loop:
    cmp %r12, %rdx
    jge .Lskip_swap
    lea (%rax,%rdx), %rsi
    lea (%rcx,%rdx), %rdi
    movsd (%r13,%rsi,8), %xmm2
    movsd (%r13,%rdi,8), %xmm3
    movsd %xmm3, (%r13,%rsi,8)
    movsd %xmm2, (%r13,%rdi,8)
    inc %rdx
    jmp .Lswap_loop
.Lskip_swap:
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax              # idx = k*n+k
    movsd (%r13,%rax,8), %xmm2   # pivot value
    lea 1(%rbx), %r8            # i = k+1
.Lscale_loop:
    cmp %r12, %r8
    jge .Lscale_done
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax              # idx = i*n+k
    movsd (%r13,%rax,8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    inc %r8
    jmp .Lscale_loop
.Lscale_done:
    jmp .Lelim
.Lzero_case:
    cmp $0, %r15
    jne .Lelim
    lea 1(%rbx), %r15
.Lelim:
    lea 1(%rbx), %r8           # i = k+1
.Lelim_i_loop:
    cmp %r12, %r8
    jge .Lelim_i_done
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax              # idx = i*n+k
    movsd (%r13,%rax,8), %xmm3   # aik multiplier
    mov %r8, %rax
    imul %r12, %rax             # i*n
    mov %rbx, %r9
    imul %r12, %r9              # k*n
    lea 1(%rbx), %r10          # j = k+1
.Lelim_j_loop:
    cmp %r12, %r10
    jge .Lelim_j_done
    lea (%rax,%r10), %r11        # idx = i*n+j
    lea (%r9,%r10), %rdx         # idx = k*n+j
    movsd (%r13,%r11,8), %xmm0
    movsd (%r13,%rdx,8), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%r11,8)
    inc %r10
    jmp .Lelim_j_loop
.Lelim_j_done:
    inc %r8
    jmp .Lelim_i_loop
.Lelim_i_done:

    inc %rbx
    jmp .Lk_loop

.Ldone:
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size lu, .-lu
