// void gemver(long n, double alpha, double beta, double *A,
//             const double *u1, const double *v1,
//             const double *u2, const double *v2,
//             double *w, double *x,
//             const double *y, const double *z)
//
// SysV x86-64 arguments:
// rdi = n
// xmm0 = alpha
// xmm1 = beta
// rsi = A
// rdx = u1
// rcx = v1
// r8  = u2
// r9  = v2
// stack: w, x, y, z

.text
.globl gemver
.type gemver,@function

gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    // Save n
    mov %rdi, %r15          // r15 = n

    test %r15, %r15
    jle .Lend_all

    // Load stack args: w, x, y, z
    // after 6 pushes, return address is at 8(%rsp); args start at 16(%rsp)
    mov 56(%rsp), %r10      // w
    mov 64(%rsp), %r11      // x
    mov 72(%rsp), %r12      // y
    mov 80(%rsp), %r13      // z

    // Save pointers in stable registers
    // rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    // We'll use:
    // r15 = n
    // rbx = A
    // rbp = scratch
    mov %rsi, %rbx          // rbx = A

    // Save alpha/beta on stack (xmm0/xmm1 may be clobbered)
    sub $32, %rsp
    movsd %xmm0, 0(%rsp)    // alpha
    movsd %xmm1, 8(%rsp)    // beta

    // We'll need u1,v1,u2,v2,w,x,y,z pointers across loops; store in stack area too? 
    // Keep in registers where possible:
    // rdx=u1, rcx=v1, r8=u2, r9=v2, r10=w, r11=x, r12=y, r13=z, rbx=A, r15=n

    //------------------------------------------------
    // Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    //------------------------------------------------
    xor %rax, %rax          // i = 0
.Lloop1_i:
    cmp %r15, %rax
    jge .Lloop1_done

    movsd (%rdx,%rax,8), %xmm2   // u1[i]
    movsd (%r8,%rax,8), %xmm3    // u2[i]
    movddup %xmm2, %ymm2
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    mov %rax, %rbp
    imul %r15, %rbp
    lea (%rbx,%rbp,8), %r14      // r14 = &A[i*n]

    xor %rdi, %rdi                // j = 0
    mov %r15, %rsi
    and $-4, %rsi                 // rsi = n rounded down to mult of 4

.Lloop1_j_vec:
    cmp %rsi, %rdi
    jge .Lloop1_j_tail

    vmovupd (%r14,%rdi,8), %ymm4       // A[i*n+j..j+3]
    vmovupd (%rcx,%rdi,8), %ymm5       // v1[j..]
    vmovupd (%r9,%rdi,8), %ymm6        // v2[j..]
    vmulpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm3, %ymm6, %ymm6
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rdi,8)

    add $4, %rdi
    jmp .Lloop1_j_vec

.Lloop1_j_tail:
    cmp %r15, %rdi
    jge .Lloop1_j_done

    movsd (%r14,%rdi,8), %xmm4
    movsd (%rcx,%rdi,8), %xmm5
    movsd (%r9,%rdi,8), %xmm6
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm6
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, (%r14,%rdi,8)

    inc %rdi
    jmp .Lloop1_j_tail

.Lloop1_j_done:
    inc %rax
    jmp .Lloop1_i

.Lloop1_done:

    //------------------------------------------------
    // Loop 2: x[i] += beta * A[j*n+i] * y[j]   for all i, looped by j outer for column access
    // Original: for i: for j: x[i] += beta*A[j*n+i]*y[j]
    // Rewrite as: for j: for i: x[i] += beta*A[j*n+i]*y[j]  (same result, column-major friendly? 
    // Actually A[j*n+i] with i varying is contiguous in i (row j). So swap loop order to iterate
    // j outer, i inner, accessing A[j*n + i] contiguously.
    //------------------------------------------------

    vbroadcastsd 8(%rsp), %ymm7    // beta (ymm7 broadcast)
    movsd 8(%rsp), %xmm1            // beta scalar

    xor %rdi, %rdi    // j = 0
.Lloop2_j:
    cmp %r15, %rdi
    jge .Lloop2_done

    movsd (%r12,%rdi,8), %xmm2      // y[j]
    mulsd %xmm1, %xmm2               // beta*y[j]
    vbroadcastsd %xmm2, %ymm2        // broadcast beta*y[j]

    mov %rdi, %rbp
    imul %r15, %rbp
    lea (%rbx,%rbp,8), %r14          // r14 = &A[j*n]

    xor %rax, %rax                   // i = 0
    mov %r15, %rsi
    and $-4, %rsi

.Lloop2_i_vec:
    cmp %rsi, %rax
    jge .Lloop2_i_tail

    vmovupd (%r14,%rax,8), %ymm4     // A[j*n + i..i+3]
    vmovupd (%r11,%rax,8), %ymm5     // x[i..i+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)

    add $4, %rax
    jmp .Lloop2_i_vec

.Lloop2_i_tail:
    cmp %r15, %rax
    jge .Lloop2_i_done

    movsd (%r14,%rax,8), %xmm4
    movsd (%r11,%rax,8), %xmm5
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11,%rax,8)

    inc %rax
    jmp .Lloop2_i_tail

.Lloop2_i_done:
    inc %rdi
    jmp .Lloop2_j

.Lloop2_done:

    //------------------------------------------------
    // Loop 3: x[i] += z[i]
    //------------------------------------------------
    xor %rax, %rax
    mov %r15, %rsi
    and $-4, %rsi

.Lloop3_vec:
    cmp %rsi, %rax
    jge .Lloop3_tail

    vmovupd (%r11,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    add $4, %rax
    jmp .Lloop3_vec

.Lloop3_tail:
    cmp %r15, %rax
    jge .Lloop3_done

    movsd (%r11,%rax,8), %xmm4
    movsd (%r13,%rax,8), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r11,%rax,8)

    inc %rax
    jmp .Lloop3_tail

.Lloop3_done:

    //------------------------------------------------
    // Loop 4: w[i] += alpha * A[i*n+j] * x[j]  (sum over j, row i contiguous)
    //------------------------------------------------
    movsd 0(%rsp), %xmm0             // alpha scalar
    vbroadcastsd %xmm0, %ymm0         // alpha broadcast

    xor %rax, %rax       // i = 0
.Lloop4_i:
    cmp %r15, %rax
    jge .Lloop4_done

    mov %rax, %rbp
    imul %r15, %rbp
    lea (%rbx,%rbp,8), %r14        // r14 = &A[i*n]

    vxorpd %ymm6, %ymm6, %ymm6     // accumulator vector = 0
    xorpd %xmm5, %xmm5              // scalar accumulator

    xor %rdi, %rdi
    mov %r15, %rsi
    and $-4, %rsi

.Lloop4_j_vec:
    cmp %rsi, %rdi
    jge .Lloop4_j_tail

    vmovupd (%r14,%rdi,8), %ymm4    // A[i*n+j..]
    vmovupd (%r11,%rdi,8), %ymm3    // x[j..]
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6

    add $4, %rdi
    jmp .Lloop4_j_vec

.Lloop4_j_tail:
    cmp %r15, %rdi
    jge .Lloop4_j_done

    movsd (%r14,%rdi,8), %xmm4
    movsd (%r11,%rdi,8), %xmm3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm5

    inc %rdi
    jmp .Lloop4_j_tail

.Lloop4_j_done:
    // horizontal sum of ymm6 into xmm5-accumulated total
    vextractf128 $1, %ymm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    haddpd %xmm6, %xmm6
    addsd %xmm6, %xmm5             // xmm5 = total sum for row i

    mulsd %xmm0, %xmm5              // alpha * sum
    movsd (%r10,%rax,8), %xmm4
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r10,%rax,8)

    inc %rax
    jmp .Lloop4_i

.Lloop4_done:

    add $32, %rsp

.Lend_all:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gemver, .-gemver
