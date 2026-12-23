# gemm.S -- C = alpha*A*B + beta*C for row-major double precision matrices.
#
# ABI: x86-64 System V, Linux, GNU assembler (AT&T syntax).
#
#   void gemm(long ni, long nj, long nk, double alpha, double beta,
#             double *C, const double *A, const double *B);
#
# Register mapping on entry:
#   ni -> rdi    nj -> rsi    nk -> rdx
#   alpha -> xmm0    beta -> xmm1
#   C -> rcx    A -> r8    B -> r9
#
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major (element (i,j)
# of a matrix with c columns lives at offset i*c + j).  C is read and
# overwritten:  C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j].
#
# Implementation: for every row of C the products are accumulated in
# vector registers while walking down the k dimension (so the C row and
# the B column chunk stay in registers), using FMA and up to 8 parallel
# accumulators (32 doubles in flight), then 16 / 4 wide chunks and a
# scalar cleanup for the remainder columns.  No runtime size is assumed.
# Instruction set: AVX (YMM) + FMA (available on every AVX2 part),
# no AVX-512, no calls.

        .text
        .globl  gemm
        .p2align 4
        .type   gemm, @function
gemm:
        push    %rbx                    # callee-saved registers used below
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        sub     $32, %rsp               # scratch area for scalar broadcasts
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm0      # ymm0 = alpha in all lanes
        vbroadcastsd 8(%rsp), %ymm1     # ymm1 = beta  in all lanes

        mov     %rdi, %r15              # rows that remain (ni)
        mov     %rsi, %rbx              # nj
        mov     %rsi, %r11
        shl     $3, %r11                # 8*nj: byte stride of C and B rows
        mov     %rdx, %r14              # nk
        mov     %rdx, %r10
        shl     $3, %r10                # 8*nk: byte stride of A rows
        mov     %rcx, %r13              # current C row pointer
        mov     %r8,  %r12              # current A row pointer
                                        # r9 = B base pointer (never changes)

.Lrow:                                  # -------- one row of C --------
        test    %r15, %r15
        je      .Ldone

        mov     %rbx, %rsi              # rsi = columns remaining
        mov     %r13, %rdi              # rdi = C chunk pointer
        mov     %r9,  %rdx              # rdx = B chunk pointer (same columns)
.Lchunk32:                              # --- 32 columns: 8 accumulators ---
        cmp     $32, %rsi
        jb      .Lchunk16
        vxorpd  %ymm2, %ymm2, %ymm2     # accumulators = 0
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        mov     %r14, %rcx              # rcx = k counter
        mov     %r12, %r8               # r8 = &A[i][k]
        mov     %rdx, %rax              # rax = &B[k][j]
.Lk32:
        vbroadcastsd (%r8), %ymm4       # ymm4 = A[i][k]
        vfmadd231pd (%rax),    %ymm4, %ymm2
        vfmadd231pd 32(%rax),  %ymm4, %ymm3
        vfmadd231pd 64(%rax),  %ymm4, %ymm5
        vfmadd231pd 96(%rax),  %ymm4, %ymm6
        vfmadd231pd 128(%rax), %ymm4, %ymm7
        vfmadd231pd 160(%rax), %ymm4, %ymm8
        vfmadd231pd 192(%rax), %ymm4, %ymm9
        vfmadd231pd 224(%rax), %ymm4, %ymm10
        add     $8, %r8                 # next element of A
        add     %r11, %rax              # next row of B
        dec     %rcx
        jne     .Lk32
        vmulpd  %ymm0, %ymm2, %ymm2     # acc = alpha*acc + beta*C
        vfmadd231pd (%rdi), %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        vmulpd  %ymm0, %ymm3, %ymm3
        vfmadd231pd 32(%rdi), %ymm1, %ymm3
        vmovupd %ymm3, 32(%rdi)
        vmulpd  %ymm0, %ymm5, %ymm5
        vfmadd231pd 64(%rdi), %ymm1, %ymm5
        vmovupd %ymm5, 64(%rdi)
        vmulpd  %ymm0, %ymm6, %ymm6
        vfmadd231pd 96(%rdi), %ymm1, %ymm6
        vmovupd %ymm6, 96(%rdi)
        vmulpd  %ymm0, %ymm7, %ymm7
        vfmadd231pd 128(%rdi), %ymm1, %ymm7
        vmovupd %ymm7, 128(%rdi)
        vmulpd  %ymm0, %ymm8, %ymm8
        vfmadd231pd 160(%rdi), %ymm1, %ymm8
        vmovupd %ymm8, 160(%rdi)
        vmulpd  %ymm0, %ymm9, %ymm9
        vfmadd231pd 192(%rdi), %ymm1, %ymm9
        vmovupd %ymm9, 192(%rdi)
        vmulpd  %ymm0, %ymm10, %ymm10
        vfmadd231pd 224(%rdi), %ymm1, %ymm10
        vmovupd %ymm10, 224(%rdi)
        add     $256, %rdi
        add     $256, %rdx
        sub     $32, %rsi
        jmp     .Lchunk32
.Lchunk16:                              # --- 16 columns: 4 accumulators ---
        cmp     $16, %rsi
        jb      .Lchunk4
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        mov     %r14, %rcx
        mov     %r12, %r8
        mov     %rdx, %rax
.Lk16:
        vbroadcastsd (%r8), %ymm4
        vfmadd231pd (%rax),    %ymm4, %ymm2
        vfmadd231pd 32(%rax),  %ymm4, %ymm3
        vfmadd231pd 64(%rax),  %ymm4, %ymm5
        vfmadd231pd 96(%rax),  %ymm4, %ymm6
        add     $8, %r8
        add     %r11, %rax
        dec     %rcx
        jne     .Lk16
        vmulpd  %ymm0, %ymm2, %ymm2
        vfmadd231pd (%rdi), %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        vmulpd  %ymm0, %ymm3, %ymm3
        vfmadd231pd 32(%rdi), %ymm1, %ymm3
        vmovupd %ymm3, 32(%rdi)
        vmulpd  %ymm0, %ymm5, %ymm5
        vfmadd231pd 64(%rdi), %ymm1, %ymm5
        vmovupd %ymm5, 64(%rdi)
        vmulpd  %ymm0, %ymm6, %ymm6
        vfmadd231pd 96(%rdi), %ymm1, %ymm6
        vmovupd %ymm6, 96(%rdi)
        add     $128, %rdi
        add     $128, %rdx
        sub     $16, %rsi
        jmp     .Lchunk16
.Lchunk4:                               # --- 4 columns: 1 accumulator ---
        cmp     $4, %rsi
        jb      .Ltail
        vxorpd  %ymm2, %ymm2, %ymm2
        mov     %r14, %rcx
        mov     %r12, %r8
        mov     %rdx, %rax
.Lk4:
        vbroadcastsd (%r8), %ymm4
        vfmadd231pd (%rax), %ymm4, %ymm2
        add     $8, %r8
        add     %r11, %rax
        dec     %rcx
        jne     .Lk4
        vmulpd  %ymm0, %ymm2, %ymm2
        vfmadd231pd (%rdi), %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        add     $32, %rdi
        add     $32, %rdx
        sub     $4, %rsi
        jmp     .Lchunk4
.Ltail:                                 # --- remaining 0..3 columns, scalar ---
        test    %rsi, %rsi
        je      .Lrowdone
.Lsc:
        vxorpd  %xmm2, %xmm2, %xmm2     # scalar accumulator = 0
        mov     %r14, %rcx
        mov     %r12, %r8
        mov     %rdx, %rax
.Lks:
        vmovsd  (%r8), %xmm4            # xmm4 = A[i][k]
        vfmadd231sd (%rax), %xmm4, %xmm2
        add     $8, %r8
        add     %r11, %rax
        dec     %rcx
        jne     .Lks
        vmulsd  %xmm0, %xmm2, %xmm2     # acc *= alpha
        vfmadd231sd (%rdi), %xmm1, %xmm2    # acc += beta * C[i][j]
        vmovsd  %xmm2, (%rdi)
        add     $8, %rdi
        add     $8, %rdx
        dec     %rsi
        jne     .Lsc
.Lrowdone:
        add     %r10, %r12              # advance to next row of A
        add     %r11, %r13              # ... and next row of C
        dec     %r15
        jne     .Lrow

.Ldone:
        add     $32, %rsp
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
