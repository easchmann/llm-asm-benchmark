# mm3: computes E = A*B, F = C*D, G = E*F (all row-major double matrices)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# SysV calling convention:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack: A, B, F, C, D, G

.text

# Generic matrix multiply:
#   dst (rows x cols) = src1 (rows x inner) * src2 (inner x cols)
# All operands are byte offsets (into our local stack frame) holding
# the relevant 64-bit value (size or pointer).
.macro MATMUL ROWS_OFF, COLS_OFF, INNER_OFF, SRC1_OFF, SRC2_OFF, DST_OFF
    mov \ROWS_OFF(%rsp), %r12      # rows
    mov \COLS_OFF(%rsp), %r13      # cols
    mov \INNER_OFF(%rsp), %r14     # inner
    mov \SRC1_OFF(%rsp), %r15      # src1 ptr
    mov \SRC2_OFF(%rsp), %rbx      # src2 ptr
    mov \DST_OFF(%rsp), %rbp       # dst ptr

    xor %rax, %rax                 # i = 0
1:
    cmp %r12, %rax
    jge 2f

    # row_ptr1 = src1 + i*inner*8
    mov %rax, %rcx
    imul %r14, %rcx
    lea (%r15,%rcx,8), %r8

    xor %r10, %r10                 # j = 0
3:
    cmp %r13, %r10
    jge 4f

    # col_ptr2 = src2 + j*8
    lea (%rbx,%r10,8), %r9

    pxor %xmm0, %xmm0
    mov %r8, %rsi
    mov %r9, %rdi
    xor %rdx, %rdx                 # k = 0
5:
    cmp %r14, %rdx
    jge 6f
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    lea (%rdi,%r13,8), %rdi         # advance by cols*8 (row stride in src2)
    inc %rdx
    jmp 5b
6:
    # dst[i*cols + j] = sum
    mov %rax, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    lea (%rbp,%rcx,8), %rdx
    movsd %xmm0, (%rdx)

    inc %r10
    jmp 3b
4:
    inc %rax
    jmp 1b
2:
.endm

.globl mm3
.type mm3,@function
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    sub $96, %rsp

    # store register arguments into local frame
    mov %rdi, 0(%rsp)      # ni
    mov %rsi, 8(%rsp)      # nj
    mov %rdx, 16(%rsp)     # nk
    mov %rcx, 24(%rsp)     # nl
    mov %r8,  32(%rsp)     # nm
    mov %r9,  40(%rsp)     # E

    # stack arguments: at entry they were at entry_rsp+8 (A), +16(B), +24(F),
    # +32(C), +40(D), +48(G). We've pushed 48 bytes (6 regs) and sub'd 96,
    # so entry_rsp = current_rsp + 144.
    mov 152(%rsp), %rax    # A
    mov %rax, 48(%rsp)
    mov 160(%rsp), %rax    # B
    mov %rax, 56(%rsp)
    mov 168(%rsp), %rax    # F
    mov %rax, 64(%rsp)
    mov 176(%rsp), %rax    # C
    mov %rax, 72(%rsp)
    mov 184(%rsp), %rax    # D
    mov %rax, 80(%rsp)
    mov 192(%rsp), %rax    # G
    mov %rax, 88(%rsp)

    # Frame layout:
    # 0:ni 8:nj 16:nk 24:nl 32:nm 40:E 48:A 56:B 64:F 72:C 80:D 88:G

    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    MATMUL 0, 8, 16, 48, 56, 40

    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    MATMUL 8, 24, 32, 72, 80, 64

    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    MATMUL 0, 24, 8, 40, 64, 88

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size mm3, .-mm3
