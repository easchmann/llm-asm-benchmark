// void heat3d(long tsteps, long n, double *A, double *B)
//
// SysV AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
//
// A and B are n x n x n, index (i,j,k) -> ((i*n + j)*n + k), last index fastest.
// Repeat tsteps times:
//   for interior (1<=i,j,k<=n-2):
//     B[i][j][k] = A[i][j][k]
//                + 0.125*(A[i-1][j][k] + A[i+1][j][k] - 2*A[i][j][k])
//                + 0.125*(A[i][j-1][k] + A[i][j+1][k] - 2*A[i][j][k])
//                + 0.125*(A[i][j][k-1] + A[i][j][k+1] - 2*A[i][j][k])
//   then the same computation performed from B back into A.
// Boundary elements of A and B are never modified.

.text
.globl heat3d
.type heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp              // keep stack 16-byte aligned across 'call's

    mov %rdi, %r12            // tsteps
    mov %rsi, %r13            // n
    mov %rdx, %r14            // A
    mov %rcx, %r15            // B

    test %r12, %r12
    jle .Lh_done

    xor %rbx, %rbx            // step = 0

.Lh_step_loop:
    cmp %rbx, %r12
    jge .Lh_done

    // pass A -> B
    mov %r14, %rdi
    mov %r15, %rsi
    mov %r13, %rdx
    call heat3d_pass

    // pass B -> A
    mov %r15, %rdi
    mov %r14, %rsi
    mov %r13, %rdx
    call heat3d_pass

    inc %rbx
    jmp .Lh_step_loop

.Lh_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size heat3d, .-heat3d

// --------------------------------------------------------------------
// heat3d_pass(double *src, double *dst, long n)
//   rdi = src, rsi = dst, rdx = n
//
// Writes dst's interior points from src; boundary of dst left untouched
// (it already holds the correct, unchanging boundary value).
//
// Fixed register allocation for the whole function body (no clobbering):
//   r9  : n
//   r12 : i-stride in bytes = n*n*8
//   r13 : j-stride in bytes = n*8
//   r15 : upper bound (inclusive) for i, j, k = n-2
//   r14 : i  (outer loop counter)
//   rbx : j  (middle loop counter)
//   rdx : k  (inner loop counter)
//   r10 : src base pointer
//   r11 : dst base pointer
//   rbp : &src[i][j][0]   (per i,j)
//   rcx : &dst[i][j][0]   (per i,j)
//   rax, rsi, r8 : scratch / neighbour addresses
//   xmm0-xmm7 : scratch
// --------------------------------------------------------------------
    .type heat3d_pass, @function
heat3d_pass:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r10       // src pointer
    mov %rsi, %r11       // dst pointer
    mov %rdx, %r9        // n

    // i-stride bytes = n*n*8
    mov %r9, %rax
    imul %r9, %rax
    shl $3, %rax
    mov %rax, %r12

    // j-stride bytes = n*8
    mov %r9, %rax
    shl $3, %rax
    mov %rax, %r13

    // upper bound inclusive = n-2
    mov %r9, %r15
    sub $2, %r15

    cmp $1, %r15
    jl .Lpass_done

    mov $1, %r14          // i = 1
.Lp_i_loop:
    cmp %r14, %r15
    jl .Lpass_done

    mov $1, %rbx           // j = 1
.Lp_j_loop:
    cmp %rbx, %r15
    jl .Lp_i_next

    // element index of (i,j,0) = (i*n + j)*n ; byte offset = index*8
    mov %r14, %rax
    imul %r9, %rax          // i*n
    add %rbx, %rax          // i*n + j
    imul %r9, %rax          // (i*n+j)*n
    shl $3, %rax             // to bytes

    lea (%r10,%rax), %rbp    // rbp = &src[i][j][0]
    lea (%r11,%rax), %rcx    // rcx = &dst[i][j][0]

    mov $1, %rdx             // k = 1

.Lp_k_loop:
    cmp %rdx, %r15
    jl .Lp_j_next

    lea (%rdx,%rdx), %rax      // (unused helper, overwritten next line)
    mov %rdx, %rax
    shl $3, %rax               // rax = k*8

    lea (%rbp,%rax), %rsi       // rsi = &src[i][j][k]  (center address)

    movsd (%rsi), %xmm0           // center
    movapd %xmm0, %xmm1
    addsd %xmm1, %xmm1             // xmm1 = 2*center

    // k-axis: (k-1)+(k+1)
    movsd -8(%rsi), %xmm2
    addsd 8(%rsi), %xmm2
    subsd %xmm1, %xmm2              // xmm2 = k-axis second difference

    // j-axis: addr +/- r13
    lea (%rsi,%r13), %r8           // &src[i][j+1][k]
    movsd (%r8), %xmm3
    neg %r13
    lea (%rsi,%r13), %r8           // &src[i][j-1][k]
    neg %r13                       // restore r13 to positive stride
    addsd (%r8), %xmm3
    subsd %xmm1, %xmm3              // xmm3 = j-axis second difference

    // i-axis: addr +/- r12
    lea (%rsi,%r12), %r8           // &src[i+1][j][k]
    movsd (%r8), %xmm4
    neg %r12
    lea (%rsi,%r12), %r8           // &src[i-1][j][k]
    neg %r12                       // restore r12 to positive stride
    addsd (%r8), %xmm4
    subsd %xmm1, %xmm4              // xmm4 = i-axis second difference

    // sum the three second differences, scale by 0.125, add center
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2              // xmm2 = sum of 3 second differences
    mulsd .Lconst_eighth(%rip), %xmm2
    addsd %xmm0, %xmm2              // xmm2 = result

    lea (%rcx,%rax), %r8            // &dst[i][j][k]
    movsd %xmm2, (%r8)

.Lp_j_next_k:
    inc %rdx
    jmp .Lp_k_loop

.Lp_j_next:
    inc %rbx
    jmp .Lp_j_loop

.Lp_i_next:
    inc %r14
    jmp .Lp_i_loop

.Lpass_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size heat3d_pass, .-heat3d_pass

.section .rodata
.align 8
.Lconst_eighth:
    .double 0.125
