# x86-64 AT&T syntax, SysV ABI
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)

.section .rodata
.align 8
six_const:
    .double 6.0

.text

#-----------------------------------------------------------------
# APPLY usrc, vdst
#   usrc, vdst : memory operands holding the base pointers of u and v
#   Computes v = A*u for the 7-point stencil described in the task.
#   Uses: rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,xmm0,xmm1
#   Persistent (untouched): r12=nx,r13=ny,r14=nz,r15=n,rbx=iters,
#                            xmm14=6.0 constant, xmm15=rr
#-----------------------------------------------------------------
.macro APPLY usrc, vdst
    mov \usrc, %rsi        # cur_u
    mov \vdst, %rdi        # cur_v

    mov %r13, %r8
    imul %r14, %r8
    shl $3, %r8             # stride_i_bytes = ny*nz*8

    mov %r14, %r9
    shl $3, %r9              # stride_j_bytes = nz*8

    xor %rax, %rax           # i = 0
.Lapp_i\@:
    cmp %r12, %rax
    jge .Lapp_i_end\@
    xor %rcx, %rcx            # j = 0
.Lapp_j\@:
    cmp %r13, %rcx
    jge .Lapp_j_end\@
    xor %rdx, %rdx              # k = 0
.Lapp_k\@:
    cmp %r14, %rdx
    jge .Lapp_k_end\@

    movsd (%rsi), %xmm0
    mulsd %xmm14, %xmm0         # s = 6 * u[c]

    test %rax, %rax
    jz .Lapp_skip_im\@
    mov %rsi, %r10
    sub %r8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
.Lapp_skip_im\@:

    lea 1(%rax), %r11
    cmp %r12, %r11
    jge .Lapp_skip_ip\@
    mov %rsi, %r10
    add %r8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
.Lapp_skip_ip\@:

    test %rcx, %rcx
    jz .Lapp_skip_jm\@
    mov %rsi, %r10
    sub %r9, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
.Lapp_skip_jm\@:

    lea 1(%rcx), %r11
    cmp %r13, %r11
    jge .Lapp_skip_jp\@
    mov %rsi, %r10
    add %r9, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
.Lapp_skip_jp\@:

    test %rdx, %rdx
    jz .Lapp_skip_km\@
    mov %rsi, %r10
    sub $8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
.Lapp_skip_km\@:

    lea 1(%rdx), %r11
    cmp %r14, %r11
    jge .Lapp_skip_kp\@
    mov %rsi, %r10
    add $8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
.Lapp_skip_kp\@:

    movsd %xmm0, (%rdi)

    add $8, %rsi
    add $8, %rdi
    inc %rdx
    jmp .Lapp_k\@
.Lapp_k_end\@:
    inc %rcx
    jmp .Lapp_j\@
.Lapp_j_end\@:
    inc %rax
    jmp .Lapp_i\@
.Lapp_i_end\@:
.endm

#-----------------------------------------------------------------
# DOT aptr, bptr
#   Computes sum_{i=0}^{n-1} a[i]*b[i], result left in xmm0.
#   Uses: rax,r10,r11,xmm0,xmm4,xmm5. Needs r15 = n.
#-----------------------------------------------------------------
.macro DOT aptr, bptr
    mov \aptr, %r10
    mov \bptr, %r11
    lea (%r10,%r15,8), %rax
    pxor %xmm0, %xmm0
.Ldot_loop\@:
    cmp %rax, %r10
    jge .Ldot_end\@
    movsd (%r10), %xmm4
    movsd (%r11), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0
    add $8, %r10
    add $8, %r11
    jmp .Ldot_loop\@
.Ldot_end\@:
.endm

.globl cg
.type cg,@function
cg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $40, %rsp

    mov %rdi, %r12          # nx
    mov %rsi, %r13          # ny
    mov %rdx, %r14          # nz
    mov %rcx, %rbx          # iters
    mov %r8, 0(%rsp)        # b
    mov %r9, 8(%rsp)        # x

    mov 88(%rsp), %rax      # work (7th arg from stack)
    mov %rax, 16(%rsp)      # r = work

    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r15          # n = nx*ny*nz

    mov 16(%rsp), %rax
    lea (%rax,%r15,8), %rdx
    mov %rdx, 24(%rsp)      # p = work + n
    lea (%rdx,%r15,8), %rdx
    mov %rdx, 32(%rsp)      # q = work + 2n

    movsd six_const(%rip), %xmm14

    # ---- apply(nx,ny,nz, x, q) ----
    APPLY 8(%rsp), 32(%rsp)

    # ---- r[i] = b[i] - q[i]; p[i] = r[i] ----
    mov 0(%rsp), %rsi       # b
    mov 32(%rsp), %rdi      # q
    mov 16(%rsp), %rcx      # r
    mov 24(%rsp), %rdx      # p
    lea (%rsi,%r15,8), %rax
.Linit_loop:
    cmp %rax, %rsi
    jge .Linit_end
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)
    movsd %xmm0, (%rdx)
    add $8, %rsi
    add $8, %rdi
    add $8, %rcx
    add $8, %rdx
    jmp .Linit_loop
.Linit_end:

    DOT 16(%rsp), 16(%rsp)
    movsd %xmm0, %xmm15      # rr

.Lmain_loop:
    test %rbx, %rbx
    jz .Lmain_end
    dec %rbx

    APPLY 24(%rsp), 32(%rsp)         # apply(p -> q)

    DOT 24(%rsp), 32(%rsp)            # xmm0 = dot(p,q)
    movsd %xmm15, %xmm1
    divsd %xmm0, %xmm1                 # alpha = rr / dot(p,q)

    mov 8(%rsp), %rsi         # x
    mov 24(%rsp), %rdi        # p
    mov 16(%rsp), %rcx        # r
    mov 32(%rsp), %rdx        # q
    lea (%rsi,%r15,8), %rax
.Lupd1_loop:
    cmp %rax, %rsi
    jge .Lupd1_end
    movsd (%rdi), %xmm2        # p[i]
    mulsd %xmm1, %xmm2          # alpha*p[i]
    movsd (%rsi), %xmm3         # x[i]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rsi)         # x[i] updated

    movsd (%rdx), %xmm2         # q[i]
    mulsd %xmm1, %xmm2          # alpha*q[i]
    movsd (%rcx), %xmm3         # r[i]
    subsd %xmm2, %xmm3
    movsd %xmm3, (%rcx)         # r[i] updated

    add $8, %rsi
    add $8, %rdi
    add $8, %rcx
    add $8, %rdx
    jmp .Lupd1_loop
.Lupd1_end:

    DOT 16(%rsp), 16(%rsp)       # xmm0 = rr_new
    movsd %xmm0, %xmm2
    divsd %xmm15, %xmm2            # beta = rr_new / rr_old
    movsd %xmm0, %xmm15            # rr = rr_new

    mov 16(%rsp), %rsi      # r
    mov 24(%rsp), %rdi      # p
    lea (%rsi,%r15,8), %rax
.Lupd2_loop:
    cmp %rax, %rsi
    jge .Lupd2_end
    movsd (%rdi), %xmm3       # p[i]
    mulsd %xmm2, %xmm3          # beta*p[i]
    movsd (%rsi), %xmm4         # r[i]
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdi)         # p[i] updated
    add $8, %rsi
    add $8, %rdi
    jmp .Lupd2_loop
.Lupd2_end:

    jmp .Lmain_loop
.Lmain_end:

    movsd %xmm15, %xmm0

    add $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size cg, .-cg
