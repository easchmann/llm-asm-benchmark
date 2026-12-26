    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp

    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Parameters
    mov     %rdi, %r15        # tsteps
    mov     %rsi, %r14        # n
    mov     %rdx, %r13        # A
    mov     %rcx, %r12        # B

    # Compute n-2 (interior count per row)
    mov     %r14, %r10
    sub     $2, %r10          # r10 = n-2

    # Row stride in bytes = n * 8
    mov     %r14, %rax
    shl     $3, %rax
    mov     %rax, %r14        # r14 = row stride bytes

    # Load 0.2 into xmm5
    mov     $0x3FC999999999999A, %rax
    movq    %rax, %xmm5

    # Main tsteps loop
.Ltstep_loop:
    test    %r15, %r15
    jz      .Ldone
    dec     %r15

    # ---- Update B from A ----
    # Source A row 1, dest B row 1
    mov     %r13, %rbx        # A pointer (current row)
    mov     %r12, %rcx        # B pointer (current row)
    add     %r14, %rbx        # skip row 0
    add     %r14, %rcx

    xor     %r8d, %r8d        # interior row index (0..n-3)
.LB_row_loop:
    cmp     %r10, %r8
    jge     .LB_done

    # Process interior columns: j = 1 .. n-2
    # We process 4 doubles at a time using AVX, plus scalar remainder
    lea     (%rbx), %rax      # A row start
    lea     (%rcx), %rdx      # B row start
    add     $8, %rax          # column 1 (skip border)
    add     $8, %rdx

    mov     %r10, %rsi        # n-2 interior count
    shr     $2, %rsi          # number of 4-element vectors
    mov     %rsi, %r9
    shl     $2, %r9           # elements handled by vectors

    # Vector loop
    xor     %rdi, %rdi
.LB_vec_loop:
    cmp     %r9, %rdi
    jge     .LB_scalar_start

    # Address for columns j = rdi*4+1 .. rdi*4+4
    lea     (%rax,%rdi,8), %rsi    # A + col offset (in bytes)
    lea     (%rdx,%rdi,8), %rcx    # B + col offset

    vmovupd (%rsi), %ymm0      # center
    vmovupd -8(%rsi), %ymm1    # left
    vmovupd 8(%rsi), %ymm2     # right

    # up: row above
    mov     %rsi, %r11
    sub     %r14, %r11
    vmovupd (%r11), %ymm3

    # down: row below
    mov     %rsi, %r11
    add     %r14, %r11
    vmovupd (%r11), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vbroadcastsd %xmm5, %ymm6
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    add     $4, %rdi
    jmp     .LB_vec_loop

.LB_scalar_start:
    # scalar remainder (0-3 elements)
    mov     %r10, %rsi
    and     $3, %rsi          # remain == n-2 mod 4
    test    %rsi, %rsi
    jz      .LB_next_row

    # Start position for remainder
    lea     (%rax,%r9,8), %rsi    # A + offset for remainder start
    lea     (%rdx,%r9,8), %rcx    # B + offset

    xor     %rdi, %rdi
.LB_scalar_loop:
    cmp     %rsi, %rdi
    jge     .LB_next_row

    movsd   (%rsi,%rdi,8), %xmm0   # center
    movsd   -8(%rsi,%rdi,8), %xmm1 # left
    addsd   %xmm1, %xmm0
    movsd   8(%rsi,%rdi,8), %xmm1  # right
    addsd   %xmm1, %xmm0

    mov     %rsi, %r11
    sub     %r14, %r11
    movsd   (%r11,%rdi,8), %xmm1   # up
    addsd   %xmm1, %xmm0

    mov     %rsi, %r11
    add     %r14, %r11
    movsd   (%r11,%rdi,8), %xmm1   # down
    addsd   %xmm1, %xmm0

    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rdi,8)

    inc     %rdi
    jmp     .LB_scalar_loop

.LB_next_row:
    add     %r14, %rbx        # advance to next row
    add     %r14, %rcx
    inc     %r8
    jmp     .LB_row_loop
.LB_done:

    # ---- Update A from B ----
    mov     %r12, %rbx        # source B
    mov     %r13, %rcx        # dest A
    add     %r14, %rbx
    add     %r14, %rcx

    xor     %r8d, %r8d
.LA_row_loop:
    cmp     %r10, %r8
    jge     .LA_done

    lea     (%rbx), %rax
    lea     (%rcx), %rdx
    add     $8, %rax
    add     $8, %rdx

    mov     %r10, %rsi
    shr     $2, %rsi
    mov     %rsi, %r9
    shl     $2, %r9

    xor     %rdi, %rdi
.LA_vec_loop:
    cmp     %r9, %rdi
    jge     .LA_scalar_start

    lea     (%rax,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rcx

    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2

    mov     %rsi, %r11
    sub     %r14, %r11
    vmovupd (%r11), %ymm3

    mov     %rsi, %r11
    add     %r14, %r11
    vmovupd (%r11), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vbroadcastsd %xmm5, %ymm6
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    add     $4, %rdi
    jmp     .LA_vec_loop

.LA_scalar_start:
    mov     %r10, %rsi
    and     $3, %rsi
    test    %rsi, %rsi
    jz      .LA_next_row

    lea     (%rax,%r9,8), %rsi
    lea     (%rdx,%r9,8), %rcx

    xor     %rdi, %rdi
.LA_scalar_loop:
    cmp     %rsi, %rdi
    jge     .LA_next_row

    movsd   (%rsi,%rdi,8), %xmm0
    movsd   -8(%rsi,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rsi,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0

    mov     %rsi, %r11
    sub     %r14, %r11
    movsd   (%r11,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0

    mov     %rsi, %r11
    add     %r14, %r11
    movsd   (%r11,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0

    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rdi,8)

    inc     %rdi
    jmp     .LA_scalar_loop

.LA_next_row:
    add     %r14, %rbx
    add     %r14, %rcx
    inc     %r8
    jmp     .LA_row_loop
.LA_done:

    jmp     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d
