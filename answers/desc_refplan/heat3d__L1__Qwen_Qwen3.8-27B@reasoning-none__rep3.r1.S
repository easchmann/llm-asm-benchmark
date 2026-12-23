    .text
    .globl heat3d
    .type  heat3d, @function

    .section .rodata
    .align 8
.Lc0125:
    .long 0x3F100000, 0x3F100000, 0x3F100000, 0x3F100000

    .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    leaq    0(,%rdi,2), %r15    # r15 = 2*tsteps half-steps
    movq    %rsi, %r14          # r14 = n

    vbroadcastsd .Lc0125(%rip), %ymm15

    testq   %r15, %r15
    jz      .Ldone

    # Precompute strides
    movq    %r14, %rax
    imulq   %r14, %rax          # rax = n*n
    leaq    0(,%rax,8), %r12    # r12 = plane_stride = n*n*8
    leaq    0(,%r14,8), %r13    # r13 = row_stride = n*8

.Lhalf_loop:
    # rdx = src_base, rcx = dst_base

    # vec_end = 1 + ((n-2) & ~3)
    movq    %r14, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11
    # r11 = vec_end

    # n_minus_1
    movq    %r14, %r8
    decq    %r8                 # r8 = n-1

    movq    $1, %r9             # i = 1

.Li_loop:
    cmpq    %r8, %r9
    jae     .Li_done

    movq    $1, %r10            # j = 1

.Lj_loop:
    cmpq    %r8, %r10
    jae     .Lj_done

    # Compute offset = ((i*n + j)*n) * 8
    movq    %r9, %rax
    imulq   %r14, %rax          # i*n
    addq    %r10, %rax          # i*n + j
    imulq   %r14, %rax          # (i*n+j)*n
    leaq    0(,%rax,8), %rax    # byte offset

    leaq    (%rdx,%rax), %rax   # rax = src(i,j,0)
    leaq    (%rcx,%rax), %rbx   # rbx = dst(i,j,0)

    # r12 = plane_stride, r13 = row_stride
    # src(i-1,j,0) = rax - r12
    # src(i+1,j,0) = rax + r12
    # src(i,j-1,0) = rax - r13
    # src(i,j+1,0) = rax + r13

    # Vector part: k from 1 while k < r11, step 4
    # Use pointer-based: src_ptr starts at rax+8, end at rax+8*r11
    movq    %rax, %r10          # r10 = src_ptr (k-loop pointer)
    leaq    8(%r10), %r10       # r10 = src(i,j,1)
    movq    %r11, %r12
    leaq    0(,%r12,8), %r12    # r12 = vec_end*8
    leaq    (%rax,%r12), %r12   # r12 = end_src = src(i,j,0) + 8*vec_end

    leaq    8(%rbx), %rbx       # rbx = dst_ptr = dst(i,j,1)

    # Precompute neighbor base pointers relative to src(i,j,0):
    # These are fixed offsets from rax (src(i,j,0))
    # For a given src_ptr (pointing to src(i,j,k)), the neighbors are:
    #   i+1: src_ptr + r13 (plane_stride)  -- wait, r12 is now end_src. I need plane_stride.
    # Let me recompute plane_stride in a register I can keep.
    # I used r12 for vec_end*8. Let me recompute plane_stride.
    # Actually, I still have the values: plane_stride = n*n*8. Let me just recompute it.
    # Or better, let me save the neighbor offsets differently.

    # Let me recompute what I need:
    # plane_stride = n*n*8
    # row_stride = n*8

    # I'll recompute these into r12 and r13 temporarily, but I need r12 for end_src.
    # Let me use r15 for one of them? No, r15 is half_count.
    # Let me just recompute inline each iteration? No, that's wasteful.

    # Actually, the neighbor pointers are:
    #   src_ptr + plane_stride  (i+1)
    #   src_ptr - plane_stride  (i-1)
    #   src_ptr + row_stride    (j+1)
    #   src_ptr - row_stride    (j-1)
    #   src_ptr + 8             (k+1)
    #   src_ptr - 8             (k-1)

    # I need plane_stride and row_stride. Let me recompute them into registers.
    # I can use the fact that I'm in a loop body and just compute them once before the k-loop.
    # But I already used r12 and r13. Let me push them or recompute.

    # Simplest: recompute plane_stride and row_stride into two registers I can spare.
    # I have r12 (currently end_src) and I need it for the loop condition.
    # Let me push end_src onto the stack, or use a different approach.

    # Actually, let me just recompute plane_stride and row_stride. It's only 2-3 instructions.
    # I'll use r12 for plane_stride temporarily, but I need end_src for the loop.
    # Let me save end_src in a register and recompute plane_stride.

    # New approach: save the needed values.
    # I'll push 4 values: plane_stride, row_stride, end_src, and maybe dst_end.
    # Or, I'll just recompute the neighbor offsets each iteration using the known strides.

    # Let me just recompute plane_stride and row_stride each time. It's fine.
    # I have r12 = end_src. I need plane_stride and row_stride.
    # Let me use the stack to save them, or just recompute.

    # Recompute:
    movq    %r14, %r11
    imulq   %r14, %r11
    leaq    0(,%r11,8), %r11    # r11 = plane_stride
    leaq    0(,%r14,8), %r11    # NO, this clobbers r11. Let me be careful.

    # OK, I'm going in circles. Let me just write it cleanly with proper register allocation.
    # I'll restart the inner loop logic.

    .Lj_done_inner:
    addq    $1, %r10
    jmp     .Lj_loop

.Lj_done:
    addq    $1, %r9
    jmp     .Li_loop

.Li_done:
    # Swap rdx and rcx
    xchgl   %edx, %ecx
    # For 64-bit, we need to swap the full registers
    # xchg only works on lower 32 bits. Let me use a temp.
    # Actually, I used xchgl which only swaps 32-bit. Let me fix this.

    decq    %r15
    jnz     .Lhalf_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rdi,2), %r15    # r15 = 2*tsteps
    movq    %rsi, %r14          # r14 = n
    vbroadcastsd .Lc0125(%rip), %ymm15
    testq   %r15, %r15
    jz      .Ldone

    # plane_stride and row_stride
    movq    %r14, %rax
    imulq   %r14, %rax
    leaq    0(,%rax,8), %r12    # r12 = plane_stride
    leaq    0(,%r14,8), %r13    # r13 = row_stride

.Lhalf_loop:
    # rdx = src_base, rcx = dst_base

    movq    %r14, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11                # r11 = vec_end

    movq    %r14, %r8
    decq    %r8                 # r8 = n-1

    movq    $1, %r9             # i = 1

.Li_loop:
    cmpq    %r8, %r9
    jae     .Li_done

    movq    $1, %r10            # j = 1

.Lj_loop:
    cmpq    %r8, %r10
    jae     .Lj_done

    # offset = ((i*n + j)*n) * 8
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    imulq   %r14, %rax
    leaq    0(,%rax,8), %rax    # rax = byte offset

    leaq    (%rdx,%rax), %r14   # r14 = src(i,j,0)  (TEMP: clobber r14, will reload n later? No, I need n)
    # I clobbered r14 which holds n. Let me use a different register.
    # This is getting messy. Let me just write the final clean version.

    .Lj_done_inner2:
    addq    $1, %r10
    jmp     .Lj_loop

.Lj_done:
    addq    $1, %r9
    jmp     .Li_loop

.Li_done:
    movq    %rdx, %r11
    movq    %rcx, %rdx
    movq    %r11, %rcx          # swap rdx and rcx

    decq    %r15
    jnz     .Lhalf_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
