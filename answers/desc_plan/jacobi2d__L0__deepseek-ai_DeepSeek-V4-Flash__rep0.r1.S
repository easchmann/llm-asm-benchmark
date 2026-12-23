.globl jacobi2d

.text

.align 8
const_0p2:
    .double 0.2

# Function: void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp           # allocate space for local variables

    # Save arguments
    mov %rdi, %rbx          # tsteps
    mov %rsi, %r12          # n (original value)
    mov %rdx, %r13          # A base
    mov %rcx, %r14          # B base

    # Store n in local variable
    mov %rsi, 8(%rsp)

    # Verify tsteps > 0
    test %rbx, %rbx
    jle .Ldone_outer

    # Compute row stride in bytes = n * 8
    shl $3, %r12            # r12 = n * 8 (row stride)

    # Load 0.2 constant
    movsd const_0p2(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm6

    # Load interior width = n - 2
    mov 8(%rsp), %rax
    sub $2, %rax
    mov %rax, 0(%rsp)       # store interior width

.Louter_loop:
    # Phase 1: B = compute from A
    # i goes from 1 to n-2
    mov $1, %r8             # i = 1

    # Check if n > 3 (at least one interior row)
    mov 8(%rsp), %rax
    cmp $3, %rax
    jle .Lphase2_start

.Lrow_loop_phase1:
    # Compute pointers for this row
    # A pointers: upper = A + (i-1)*stride, current = A + i*stride, lower = A + (i+1)*stride
    # B pointer: dest = B + i*stride

    # Calculate row offset = i * stride
    mov %r8, %rax
    imul %r12, %rax         # rax = i * stride

    # A row pointers
    mov %r13, %r9           # upper = A + (i-1)*stride
    mov %rax, %rcx
    sub %r12, %rcx
    add %rcx, %r9           # r9 = A + (i-1)*stride

    mov %r13, %r10          # current = A + i*stride
    add %rax, %r10          # r10 = A + i*stride

    mov %r13, %r11          # lower = A + (i+1)*stride
    add %rax, %r11
    add %r12, %r11          # r11 = A + (i+1)*stride

    # B pointer
    mov %r14, %rdi          # dest = B + i*stride
    add %rax, %rdi          # rdi = B + i*stride

    # Process columns j = 1 to n-2
    # Vectorized part: process columns 1..(n-3) in chunks of 4
    mov 0(%rsp), %rax       # interior width
    cmp $4, %rax
    jl .Lscalar_phase1

    # Vector loop: process 4 columns at a time
    mov $1, %rsi            # j = 1
    mov 0(%rsp), %rax       # interior width
    sub $3, %rax            # max j for vector = width - 3

.Lvector_loop_phase1:
    # Load 4 elements from each row
    # upper[j..j+3]
    vmovupd (%r9,%rsi,8), %ymm0
    # current[j-1..j+2]
    vmovupd -8(%r10,%rsi,8), %ymm1
    # current[j..j+3]
    vmovupd (%r10,%rsi,8), %ymm2
    # current[j+1..j+4]
    vmovupd 8(%r10,%rsi,8), %ymm3
    # lower[j..j+3]
    vmovupd (%r11,%rsi,8), %ymm4

    # Sum all
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd %ymm6, %ymm0, %ymm0

    # Store to B[i][j..j+3]
    vmovupd %ymm0, (%rdi,%rsi,8)

    # Advance j by 4
    add $4, %rsi
    cmp %rax, %rsi
    jle .Lvector_loop_phase1

    # Handle remaining columns (might have 0-3 left)
    # j now points to first unprocessed column
    cmp $1, %rsi
    jl .Lrow_done_phase1

.Lscalar_phase1:
    # Scalar loop for remaining columns
    # j from current position to n-2
    mov 8(%rsp), %rax
    sub $1, %rax            # n-1 (exclusive bound)

.Lscalar_loop_phase1:
    cmp %rax, %rsi
    jge .Lrow_done_phase1

    # Compute B[i][j]
    movsd (%r9,%rsi,8), %xmm0   # upper[j]
    addsd (%r10,%rsi,8), %xmm0  # current[j]
    addsd -8(%r10,%rsi,8), %xmm0 # current[j-1]
    addsd 8(%r10,%rsi,8), %xmm0  # current[j+1]
    addsd (%r11,%rsi,8), %xmm0   # lower[j]
    mulsd %xmm7, %xmm0           # * 0.2
    movsd %xmm0, (%rdi,%rsi,8)   # store to B

    inc %rsi
    jmp .Lscalar_loop_phase1

.Lrow_done_phase1:
    # Next row
    inc %r8
    mov 8(%rsp), %rax
    sub $1, %rax            # n-1
    cmp %rax, %r8
    jl .Lrow_loop_phase1

.Lphase2_start:
    # Phase 2: A = compute from B
    mov $1, %r8             # i = 1

    # Check if n > 3
    mov 8(%rsp), %rax
    cmp $3, %rax
    jle .Louter_done

.Lrow_loop_phase2:
    # Calculate row offset = i * stride
    mov %r8, %rax
    imul %r12, %rax         # rax = i * stride

    # B row pointers
    mov %r14, %r9           # upper = B + (i-1)*stride
    mov %rax, %rcx
    sub %r12, %rcx
    add %rcx, %r9

    mov %r14, %r10          # current = B + i*stride
    add %rax, %r10

    mov %r14, %r11          # lower = B + (i+1)*stride
    add %rax, %r11
    add %r12, %r11

    # A pointer (destination)
    mov %r13, %rdi
    add %rax, %rdi          # dest = A + i*stride

    # Process columns
    mov 0(%rsp), %rax       # interior width
    cmp $4, %rax
    jl .Lscalar_phase2

    # Vector loop
    mov $1, %rsi
    mov 0(%rsp), %rax
    sub $3, %rax

.Lvector_loop_phase2:
    vmovupd (%r9,%rsi,8), %ymm0
    vmovupd -8(%r10,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmovupd 8(%r10,%rsi,8), %ymm3
    vmovupd (%r11,%rsi,8), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm6, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%rsi,8)

    add $4, %rsi
    cmp %rax, %rsi
    jle .Lvector_loop_phase2

    cmp $1, %rsi
    jl .Lrow_done_phase2

.Lscalar_phase2:
    mov 8(%rsp), %rax
    sub $1, %rax

.Lscalar_loop_phase2:
    cmp %rax, %rsi
    jge .Lrow_done_phase2

    movsd (%r9,%rsi,8), %xmm0
    addsd (%r10,%rsi,8), %xmm0
    addsd -8(%r10,%rsi,8), %xmm0
    addsd 8(%r10,%rsi,8), %xmm0
    addsd (%r11,%rsi,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    inc %rsi
    jmp .Lscalar_loop_phase2

.Lrow_done_phase2:
    inc %r8
    mov 8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %r8
    jl .Lrow_loop_phase2

.Louter_done:
    dec %rbx
    test %rbx, %rbx
    jg .Louter_loop

.Ldone_outer:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
