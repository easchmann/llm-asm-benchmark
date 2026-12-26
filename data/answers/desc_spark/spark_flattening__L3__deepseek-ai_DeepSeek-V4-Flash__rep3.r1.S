    .text
    .globl spark_flattening
    .type spark_flattening, @function

// void spark_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    // We will loop over i = 0 .. n-1
    xorl    %eax, %eax                      // i = 0, use rax as index

.Lloop:
    cmpq    %rdi, %rax                      // if i >= n, exit
    jge     .Lend

    // For each i, compute flattening for j = i-1, i, i+1
    // and take the minimum.

    // j = i-1
    leaq    -1(%rax), %r8                   // j = i-1
    call    compute_flatten_for_j
    movsd   %xmm0, %xmm15                   // best = val

    // j = i
    movq    %rax, %r8
    call    compute_flatten_for_j
    minsd   %xmm0, %xmm15

    // j = i+1
    leaq    1(%rax), %r8
    call    compute_flatten_for_j
    minsd   %xmm0, %xmm15

    // store flat[i]
    movsd   %xmm15, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lloop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

// Helper: compute flattening for a single j, passed in r8.
// The value is returned in xmm0.
// Uses rsi (q) and rdi (n) from caller.
// Clobbers r9, r10, r11, r12, r13, r14, r15, and xmm0-xmm14.
compute_flatten_for_j:
    // Compute offsets for the 5 cells j-2 .. j+2
    // Cell k is at offset (k+3)*7 in q (in doubles)
    // Use r12-r15 for temporary register saves.
    
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    // Save useful registers
    movq    %rsi, %r12                     // q
    movq    %rdi, %r13                     // n (not used here but keep safe)
    movq    %r8, %r14                      // j
    
    // Compute pointers for the 5 cells
    // p[j-2]
    leaq    -2(%r14), %r10
    // p[j-1]
    leaq    -1(%r14), %r11
    // p[j]
    movq    %r14, %r15
    // p[j+1]
    leaq    1(%r14), %rcx
    // p[j+2]
    leaq    2(%r14), %rdx
    
    // Helper: compute offset = (k+3)*7 + field
    // We'll use a macro-like sequence.
    
    // p[j-2]: offset = (j-2+3)*7 = (j+1)*7, then +4 for pressure
    leaq    (%r10,%r10,2), %r8             // 3*(j-2)
    leaq    (%r8,%r10,4), %r8              // 7*(j-2)
    leaq    21(%r8), %r8                   // +7*3 = +21 => (j-2+3)*7
    leaq    4(%r8), %r8                    // +4 for pressure
    movsd   (%r12,%r8,8), %xmm1            // p[j-2]
    
    // p[j-1]: offset = (j-1+3)*7 = (j+2)*7
    leaq    (%r11,%r11,2), %r8
    leaq    (%r8,%r11,4), %r8
    leaq    21(%r8), %r8
    leaq    4(%r8), %r8
    movsd   (%r12,%r8,8), %xmm2            // p[j-1]
    
    // p[j]: offset = (j+3)*7
    leaq    (%r15,%r15,2), %r8
    leaq    (%r8,%r15,4), %r8
    leaq    21(%r8), %r8
    leaq    4(%r8), %r8
    movsd   (%r12,%r8,8), %xmm3            // p[j]
    
    // p[j+1]: offset = (j+4)*7
    leaq    (%rcx,%rcx,2), %r8
    leaq    (%r8,%rcx,4), %r8
    leaq    28(%r8), %r8                   // +4*7 = +28
    leaq    4(%r8), %r8
    movsd   (%r12,%r8,8), %xmm4            // p[j+1]
    
    // p[j+2]: offset = (j+5)*7
    leaq    (%rdx,%rdx,2), %r8
    leaq    (%r8,%rdx,4), %r8
    leaq    35(%r8), %r8                   // +5*7 = +35
    leaq    4(%r8), %r8
    movsd   (%r12,%r8,8), %xmm5            // p[j+2]
    
    // d = |p[j+1] - p[j-1]|
    movsd   %xmm4, %xmm0
    subsd   %xmm2, %xmm0
    andpd   .Labs_mask(%rip), %xmm0        // d = abs(p[j+1]-p[j-1])
    
    // denom = |p[j+2] - p[j-2]|
    movsd   %xmm5, %xmm6
    subsd   %xmm1, %xmm6
    andpd   .Labs_mask(%rip), %xmm6
    // avoid div by zero: max(denom, 1e-99)
    movsd   .Ltiny(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    // beta = d / denom
    divsd   %xmm6, %xmm0                  // beta
    
    // Save beta in xmm8
    movsd   %xmm0, %xmm8
    
    // z = d / (gamma * p[j])
    // gamma is index 5 in cell, offset = (j+3)*7 + 5
    leaq    (%r15,%r15,2), %r8
    leaq    (%r8,%r15,4), %r8
    leaq    21(%r8), %r8
    leaq    5(%r8), %r8
    movsd   (%r12,%r8,8), %xmm6            // gamma[j]
    mulsd   %xmm3, %xmm6                   // gamma*p[j]
    // z = d/(gamma*p)
    movsd   %xmm0, %xmm1                   // d
    divsd   %xmm6, %xmm1                   // z
    
    // Check x-velocities: if vx[j+1] < vx[j-1] then compute two formulas
    // vx is index 1 in cell
    // vx[j+1]: offset = (j+4)*7 + 1
    leaq    (%rcx,%rcx,2), %r8
    leaq    (%r8,%rcx,4), %r8
    leaq    28(%r8), %r8
    leaq    1(%r8), %r8
    movsd   (%r12,%r8,8), %xmm2            // vx[j+1]
    
    // vx[j-1]: offset = (j+2)*7 + 1
    leaq    (%r11,%r11,2), %r8
    leaq    (%r8,%r11,4), %r8
    leaq    21(%r8), %r8
    leaq    1(%r8), %r8
    movsd   (%r12,%r8,8), %xmm3            // vx[j-1]
    
    ucomisd %xmm3, %xmm2
    jae     .Lval_set_one                  // if vx[j+1] >= vx[j-1], value = 1.0
    
    // Compute first: (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.10
    movsd   .Lc085(%rip), %xmm4
    subsd   %xmm8, %xmm4                   // 0.85 - beta
    mulsd   .Lten(%rip), %xmm4             // *10
    // clamp to 0..1
    xorps   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   .Lone(%rip), %xmm5
    minsd   %xmm5, %xmm4                   // val1
    
    // Compute second: (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.50
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm1, %xmm6                   // 0.75 - z
    addsd   %xmm6, %xmm6                   // *2
    // cap at 1 (no lower clamp per spec: "capped at 1")
    minsd   .Lone(%rip), %xmm6             // val2
    
    // result = max(val1, val2)
    maxsd   %xmm6, %xmm4
    movsd   %xmm4, %xmm0
    jmp     .Ldone_helper

.Lval_set_one:
    movsd   .Lone(%rip), %xmm0

.Ldone_helper:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lten:
    .double 10.0
.Lone:
    .double 1.0
    .text
    .size spark_flattening, .-spark_flattening
