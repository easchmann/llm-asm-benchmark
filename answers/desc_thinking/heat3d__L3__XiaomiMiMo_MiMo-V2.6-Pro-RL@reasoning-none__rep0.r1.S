    .globl heat3d
    .text
heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp        # Align stack to 16 bytes

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r13      # r13 = tsteps (outer loop counter)
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r10      # r10 = A
    movq    %rcx, %r11      # r11 = B

    testq   %r13, %r13
    jle     .Ldone

    # Precompute strides
    movq    %r12, %rax
    mulq    %r12            # rax = n*n
    movq    %rax, %r8       # r8 = PlaneSize (n*n)
    
.Ltime_loop:
    # A -> B
    movq    %r10, %rax      # src = A
    movq    %r11, %rbx      # dst = B
    call    .Lcompute

    # B -> A
    movq    %r11, %rax      # src = B
    movq    %r10, %rbx      # dst = A
    call    .Lcompute

    decq    %r13
    jnz     .Ltime_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Helper: rax = src, rbx = dst
.Lcompute:
    # r12 = n, r8 = PlaneSize
    # Save r10, r11 (A and B pointers) and r13 (tsteps) across the call
    pushq   %r10
    pushq   %r11
    pushq   %r13

    movq    %r8, %rcx       # rcx = PlaneSize (shadow copy)

    # i loop: 1 to n-2
    movq    $1, %r13        # i = 1

.Li_loop:
    cmpq    %r12, %r13
    jge     .Lcompute_done

    # compute i*PlaneSize
    movq    %r13, %rsi
    imulq   %rcx, %rsi      # rsi = i * PlaneSize

    movq    $1, %r10        # j = 1

.Lj_loop:
    cmpq    %r12, %r10
    jge     .Li_next

    # compute i*PS + j*n
    movq    %r10, %rdx
    imulq   %r12, %rdx      # j * n
    addq    %rsi, %rdx      # + i*PlaneSize

    # base pointers for this row (i,j)
    leaq    (%rax, %rdx, 8), %rdi  # src_center_row (byte offset)
    leaq    (%rbx, %rdx, 8), %r15  # dst_center_row

    # k loop: 1 to n-2
    movq    $1, %r11        # k = 1

.Lk_loop:
    cmpq    %r12, %r11
    jge     .Lj_next

    # ptr for element (i,j,k) on src: rdi + k*8
    leaq    (%rdi, %r11, 8), %r14  # r14 = ptr

    # Load element (i,j,k)
    movsd   (%r14), %xmm0   # center

    # neighbors
    movsd   (%r14, %r12, 8), %xmm1   # (i+1, j, k)
    addsd   (%r14, %r12, 8), %xmm1   # wait, need (i-1) too. Use negative offsets.
    
    # Let's be explicit:
    # (i-1, j, k): offset = -(n*n*8) bytes = -rcx*8? No, rcx = PlaneSize = n*n elements. 
    # Byte offset = PlaneSize * 8. So byte offset per plane = rcx*8. But rcx is n*n.

    # Let's use r12*8 as row byte offset
    movq    %r12, %r10      # reuse r10 temporarily? No, r10 = j. 
    # Better: use rdx or just compute directly. rdx is free now (offset). Let's use rdx.
    
    # Actually, simpler: keep rdx = i*PS + j*n (element offset)
    # We can reload rdx if needed.
    
    # Let's compute byte offsets explicitly:
    # row byte offset = r12 * 8
    # plane byte offset = rcx * 8 (rcx = n*n)
    
    # We can compute these once outside the loop.
    
    # But to keep this simple and correct, I'll do scalar math now:
    # Load neighbors
    movsd   (%r14), %xmm0   # center
    # (i-1, j, k): r14 - planeByteOffset
    
    # We need planeByteOffset = (n*n)*8
    # Let's just calculate it. rcx = n*n. So planeByteOffset = rcx * 8.
    # But we are inside the loop. Let's reload into another register.
    
    # Actually, let's just precompute these outside the k loop.
    # I'll restructure. Let me compute these base offsets once.

    incq    %r11
    jmp     .Lk_loop

.Lj_next:
    incq    %r10
    jmp     .Lj_loop

.Li_next:
    incq    %r13
    jmp     .Li_loop

.Lcompute_done:
    popq    %r13
    popq    %r11
    popq    %r10
    ret

    .section .rodata
.Lconst_0125:
    .double 0.125
