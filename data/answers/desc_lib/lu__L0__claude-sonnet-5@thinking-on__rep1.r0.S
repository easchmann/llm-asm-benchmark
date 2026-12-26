# x86-64 AT&T syntax, SysV ABI
# long lu(long n, double *A, long *ipiv)

.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv
    xor %r15, %r15          # info = 0

    mov %r12, %rbp
    shl $3, %rbp             # rowbytes = n*8

    vmovapd abs_mask(%rip), %xmm15

    xor %rbx, %rbx           # k = 0

k_loop:
    cmp %r12, %rbx
    jge k_loop_end

    # row k pointer -> r9
    mov %rbx, %rax
    imul %rbp, %rax
    lea (%r13,%rax), %r9

    # ---- pivot search ----
    mov %rbx, %r8             # p = k
    vmovsd (%r9,%rbx,8), %xmm0
    vandpd %xmm15, %xmm0, %xmm0

    mov %rbx, %r10
    inc %r10                  # i = k+1
    lea (%r9,%rbp), %r11       # row i pointer

pivot_loop:
    cmp %r12, %r10
    jge pivot_done
    vmovsd (%r11,%rbx,8), %xmm1
    vandpd %xmm15, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe pivot_no_update
    vmovapd %xmm1, %xmm0
    mov %r10, %r8
pivot_no_update:
    add %rbp, %r11
    inc %r10
    jmp pivot_loop
pivot_done:

    mov %r8, (%r14,%rbx,8)     # ipiv[k] = p

    # row p pointer -> r10
    mov %r8, %rax
    imul %rbp, %rax
    lea (%r13,%rax), %r10

    vmovsd (%r10,%rbx,8), %xmm1
    vxorpd %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    je pivot_is_zero

    # ---- nonzero pivot: swap + scale ----
    cmp %rbx, %r8
    je skip_swap
    xor %rdx, %rdx
swap_loop:
    cmp %r12, %rdx
    jge swap_done
    vmovsd (%r9,%rdx,8), %xmm3
    vmovsd (%r10,%rdx,8), %xmm4
    vmovsd %xmm4, (%r9,%rdx,8)
    vmovsd %xmm3, (%r10,%rdx,8)
    inc %rdx
    jmp swap_loop
swap_done:
skip_swap:
    vmovsd (%r9,%rbx,8), %xmm5   # A[k*n+k]
    mov %rbx, %r10
    inc %r10
    lea (%r9,%rbp), %r11
div_loop:
    cmp %r12, %r10
    jge div_done
    vmovsd (%r11,%rbx,8), %xmm6
    vdivsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r11,%rbx,8)
    add %rbp, %r11
    inc %r10
    jmp div_loop
div_done:
    jmp after_pivot_check

pivot_is_zero:
    test %r15, %r15
    jnz after_pivot_check
    lea 1(%rbx), %r15

after_pivot_check:
    # ---- rank-1 update ----
    mov %rbx, %r10
    inc %r10
    lea (%r9,%rbp), %r11

update_i_loop:
    cmp %r12, %r10
    jge update_done

    vbroadcastsd (%r11,%rbx,8), %ymm0

    mov %rbx, %rcx
    inc %rcx

j_vec_loop:
    mov %rcx, %rax
    add $4, %rax
    cmp %r12, %rax
    jg j_scalar_loop
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm3
    vsubpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    add $4, %rcx
    jmp j_vec_loop

j_scalar_loop:
    cmp %r12, %rcx
    jge j_loop_done
    vmovsd (%r9,%rcx,8), %xmm1
    vmovsd (%r11,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm0, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rcx,8)
    inc %rcx
    jmp j_scalar_loop

j_loop_done:
    add %rbp, %r11
    inc %r10
    jmp update_i_loop

update_done:
    inc %rbx
    jmp k_loop

k_loop_end:
    mov %r15, %rax
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size lu, .-lu
