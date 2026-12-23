    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp          # save rsp to restore stack later

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = q
    mov     %rdx, %r14          # r14 = shock
    movsd   %xmm0, %xmm15       # xmm15 = tiny (kept across whole function)

    # allocate (n+2)*8 bytes on stack for the c[] array
    lea     2(%r12), %rax
    shl     $3, %rax
    sub     %rax, %rsp
    mov     %rsp, %r15          # r15 = base of c buffer

    # ---- compute c[idx] for idx = 0 .. n+1  (cell j = idx-1) ----
    xor     %rcx, %rcx
    lea     2(%r12), %r8        # count = n+2
.Lc_loop:
    cmp     %r8, %rcx
    jge     .Lc_done
    mov     %rcx, %rax
    imul    $56, %rax, %rax     # byte offset of cell idx
    movsd   (%r13,%rax), %xmm0    # rho
    movsd   32(%r13,%rax), %xmm1  # p
    movsd   40(%r13,%rax), %xmm2  # gamma
    maxsd   %xmm15, %xmm0         # xmm0 = max(rho, tiny)
    mulsd   %xmm2, %xmm1          # xmm1 = p*gamma
    divsd   %xmm0, %xmm1          # xmm1 = p*gamma / max(rho,tiny)
    sqrtsd  %xmm1, %xmm1          # xmm1 = c
    movsd   %xmm1, (%r15,%rcx,8)
    inc     %rcx
    jmp     .Lc_loop
.Lc_done:

    # ---- main loop i = 0 .. n-1 ----
    xor     %rcx, %rcx          # i
.Ls_loop:
    cmp     %r12, %rcx
    jge     .Ls_done

    lea     1(%rcx), %rax       # idx (center), cell i
    lea     -1(%rax), %rbx      # left index  (= i,  cell i-1)
    lea     1(%rax), %rdx       # right index (= i+2, cell i+1)

    imul    $56, %rax, %r8      # byte offset center
    imul    $56, %rbx, %r9      # byte offset left
    imul    $56, %rdx, %r10     # byte offset right

    movsd   32(%r13,%r9), %xmm0   # p_left
    movsd   32(%r13,%r8), %xmm1   # p_center
    movsd   32(%r13,%r10), %xmm2  # p_right

    movsd   %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3           # xmm3 = pmin

    movsd   (%r15,%rbx,8), %xmm4   # c_left
    movsd   (%r15,%rax,8), %xmm5   # c_center
    movsd   (%r15,%rdx,8), %xmm6   # c_right

    movsd   %xmm4, %xmm7
    minsd   %xmm5, %xmm7
    minsd   %xmm6, %xmm7           # xmm7 = cmin

    movsd   8(%r13,%r10), %xmm8    # u_right
    movsd   8(%r13,%r9), %xmm9     # u_left
    subsd   %xmm9, %xmm8           # xmm8 = u_right - u_left
    mulsd   half_const(%rip), %xmm8  # xmm8 = div

    movsd   %xmm2, %xmm9
    subsd   %xmm0, %xmm9
    mulsd   half_const(%rip), %xmm9
    andpd   abs_mask(%rip), %xmm9    # xmm9 = grad

    mulsd   half_const(%rip), %xmm3  # xmm3 = 0.5*pmin
    comisd  %xmm3, %xmm9
    setae   %al                      # cond1 = (grad >= 0.5*pmin)

    mulsd   tenth_const(%rip), %xmm7 # xmm7 = 0.1*cmin
    addsd   %xmm7, %xmm8             # xmm8 = div + 0.1*cmin
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8
    setbe   %dl                      # cond2 = (div + 0.1*cmin <= 0)

    and     %dl, %al
    movzbq  %al, %rax
    mov     %rax, (%r14,%rcx,8)

    inc     %rcx
    jmp     .Ls_loop
.Ls_done:

    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
half_const:
    .double 0.5
tenth_const:
    .double 0.1
