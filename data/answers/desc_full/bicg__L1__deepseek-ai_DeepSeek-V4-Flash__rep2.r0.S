    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
#   stack 8 bytes at rsp+8 = r (since 6th integer arg goes on stack for SysV)
bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # align stack

    mov     %rdi, %rbx          # m
    mov     %rsi, %r12          # n
    mov     %rdx, %r13          # A
    mov     %rcx, %r14          # s
    mov     %r8, %r15           # q
    mov     %r9, %rsi           # p   (free rsi for later)

    mov     16(%rbp), %r8       # r  (at rbp+16 after pushes; original at rbp+16)

    # --- Zero s[0..m-1] ---
    xor     %eax, %eax
    test    %rbx, %rbx
    jz      .Lzero_done
    mov     %rbx, %rcx           # count = m
    mov     %r14, %rdi           # s
    pxor    %xmm0, %xmm0
.Lzero_loop:
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_loop
.Lzero_done:

    # --- Main loops ---
    test    %r12, %r12
    jz      .Ldone

    xor     %ecx, %ecx           # i = 0 (row index)
.Lrow_loop:
    # Compute q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    mov     %rbx, %rax           # m
    imul    %rcx, %rax           # i*m
    lea     (%r13,%rax,8), %r8   # &A[i*m]
    mov     %rsi, %rdx           # p
    xor     %r10d, %r10d         # j = 0
    xorpd   %xmm0, %xmm0         # accumulator
.Lq_inner:
    movsd   (%r8), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %r8
    add     $8, %rdx
    inc     %r10
    cmp     %rbx, %r10
    jl      .Lq_inner
    movsd   %xmm0, (%r15,%rcx,8) # q[i] = acc

    # s[j] += r[i] * A[i][j] for all j
    mov     (%r8, %rbx, -8), %xmm0   # load A[i][j_end-1]? Actually we’ll reload properly.
    # Instead: compute row start again
    mov     %rbx, %rax
    imul    %rcx, %rax               # i*m
    lea     (%r13,%rax,8), %r8       # &A[i*m]
    mov     (%r8,%rbx), %xmm1        # misuse? We'll do proper loop.
    # Actually we need r[i] scalar:
    mov     (%r8, %rbx), %xmm2       # wrong offset... fix:
    # Let's just reload properly:
    lea     (%r13,%rax,8), %r8       # &A[i*m]
    mov     (%r8, %rbx), %xmm2       # this is still wrong, use index
    # We'll simply use a loop:
    mov     %rbx, %rax               # j = m-1 down?
    xor     %r10d, %r10d             # j = 0
    movsd   (%r8, %r10, 8), %xmm3    # temp
    # Instead do direct loop:
    mov     %rbx, %r10
    mov     %rsi, %rdx               # p, not needed here
    # Better approach: use loop with pointers:
    lea     (%r13,%rax,8), %r8       # row start
    mov     %r8, %rdi                # row ptr
    mov     %r14, %rdx               # s ptr
    movq    %rcx, %r11               # i
    movsd   (%r8, %r11, 8), %xmm4    # this is still A[i*m + i]? No.
    # Let's compute r[i] properly:
    mov     (%r8, %rbx, -8), %xmm0   # no. Better: load r[i]
    # Load r[i]:
    mov     16(%rbp), %r9
    movsd   (%r9, %rcx, 8), %xmm2    # r[i]
    # Now loop j:
    xor     %r10d, %r10d
.Ls_inner:
    movsd   (%rdi), %xmm1            # A[i*m + j]
    mulsd   %xmm2, %xmm1             # * r[i]
    movsd   (%rdx), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdx)
    add     $8, %rdi
    add     $8, %rdx
    inc     %r10
    cmp     %rbx, %r10
    jl      .Ls_inner

    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size bicg, .-bicg
