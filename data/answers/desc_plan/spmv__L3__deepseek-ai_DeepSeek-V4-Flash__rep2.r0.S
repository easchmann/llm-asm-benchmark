.section .text
.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # arguments:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x, stack arg: y at 8(%rsp) after pushes

    movq 8(%rsp), %rbx        # y pointer
    movq %rsi, %r12           # save ncols
    xorl %eax, %eax           # row index = 0

.Lrow_loop:
    cmpq %rdi, %rax
    jge .Ldone

    # load start = rowptr[rax], end = rowptr[rax+1]
    movq (%rdx,%rax,8), %r13  # start
    movq 8(%rdx,%rax,8), %r14 # end

    cmpq %r13, %r14
    jne .Lprocess_row

    # empty row: y[rax] = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lrow_loop

.Lprocess_row:
    # count = end - start
    movq %r14, %rcx
    subq %r13, %rcx
    movq %rcx, %rsi           # count

    # main block count = count & ~3
    movq %rsi, %rcx
    andq $-4, %rcx
    jz .Lremainder

    # vector loop
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %r11           # k = start
    leaq (%rcx,%r13), %r10    # end main = start + main_count

.Lvector_loop:
    cmpq %r10, %r11
    jge .Lvector_done

    # load 4 val values
    vmovupd (%r8,%r11,8), %ymm1

    # load 4 col indices as 64-bit integers into xmm2
    movq (%rcx,%r11,8), %xmm2a
    # Actually need to gather with vgatherdpd, which uses ymm index register.
    # However, plan says use xmm for indices; in AVX2, vgatherdpd uses ymm index.
    # use ymm2 for indices.

    # Build the index vector manually:
    # simpler: use vpgatherqq? No, that's AVX512.
    # Since gather with 64-bit indices requires AVX2, we load 4 longs into ymm2
    # and use vgatherdpd with ymm index register.

    movq (%rcx,%r11,8), %xmm2
    vinsertf128 $1, 16(%rcx,%r11,8), %ymm2, %ymm2
    # Actually simpler: use vmovapd? Not aligned. Use vmovupd.
    vmovupd (%rcx,%r11,8), %ymm2   # 4 doubles as bits (longs)

    # Now vgatherdpd: ymm1 = mask, ymm2 = indices, r9 base
    vgatherdpd %ymm1, (%r9,%ymm2,8), %ymm3
    # ymm3 = gathered x values

    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    jmp .Lvector_loop

.Lvector_done:
    # store low 64 bits of ymm0 to y[rax]
    vmovsd %xmm0, (%rbx,%rax,8)

    # handle remainder
    movq %rsi, %rcx
    andq $3, %rcx
    jz .Lrow_done

    # scalar remainder loop
    movq %r13, %r11
    addq %r13, %rsi
    movq %rsi, %r10           # end = start + count

.Lremainder_loop:
    cmpq %r10, %r11
    jge .Lrow_done

    movsd (%r8,%r11,8), %xmm1
    movq (%rcx,%r11,8), %rsi
    movsd (%r9,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Lremainder_loop

.Lremainder:
    # count < 4, only scalar loop
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r13, %r11
    movq %r14, %r10

.Lscalar_loop:
    cmpq %r10, %r11
    jge .Lscalar_done

    movsd (%r8,%r11,8), %xmm1
    movq (%rcx,%r11,8), %rsi
    movsd (%r9,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    movsd %xmm0, (%rbx,%rax,8)
    jmp .Lrow_done

.Lrow_done:
    incq %rax
    jmp .Lrow_loop

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
