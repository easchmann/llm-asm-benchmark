.global ni_flattening
.text

/* ni_flattening(long n, const double *q, double *flat)
 * rdi = n
 * rsi = q
 * rdx = flat
 */

ni_flattening:
  push %rbp
  mov %rsp, %rbp
  push %rbx
  push %r12
  push %r13
  push %r14
  push %r15
  
  /* rdi = n, rsi = q, rdx = flat */
  mov %rdi, %r12  /* r12 = n */
  mov %rsi, %r13  /* r13 = q */
  mov %rdx, %r14  /* r14 = flat */
  
  /* Constants */
  movsd .LC_085(%rip), %xmm15  /* 0.85 */
  movsd .LC_010(%rip), %xmm14  /* 0.10 */
  movsd .LC_075(%rip), %xmm13  /* 0.75 */
  movsd .LC_050(%rip), %xmm12  /* 0.50 */
  movsd .LC_1e99(%rip), %xmm11 /* 1e-99 */
  movsd .LC_one(%rip), %xmm10  /* 1.0 */
  movsd .LC_zero(%rip), %xmm9  /* 0.0 */
  
  xor %r15, %r15  /* r15 = i = 0 */
  
.loop_start:
  cmp %r12, %r15
  jge .loop_end
  
  /* Calculate offsets for cells i-2, i-1, i, i+1, i+2 */
  /* Cell offset = 7 * (cell_idx + 2) */
  
  mov %r15, %rax
  add $2, %rax        /* rax = i + 2 for cell i */
  imul $56, %rax      /* rax = (i+2)*56 = (i+2)*7*8 */
  
  mov %r15, %rbx
  sub $2, %rbx        /* rbx = i - 2 for cell i-2 */
  add $2, %rbx        /* rbx = i for cell offset */
  imul $56, %rbx      /* rbx = i*56 */
  
  mov %r15, %rcx
  sub $1, %rcx        /* rcx = i - 1 for cell i-1 */
  add $2, %rcx        /* rcx = i + 1 for cell offset */
  imul $56, %rcx      /* rcx = (i+1)*56 */
  
  mov %r15, %r8
  add $1, %r8         /* r8 = i + 1 for cell i+1 */
  add $2, %r8         /* r8 = i + 3 for cell offset */
  imul $56, %r8       /* r8 = (i+3)*56 */
  
  mov %r15, %r9
  add $2, %r9         /* r9 = i + 2 for cell i+2 */
  add $2, %r9         /* r9 = i + 4 for cell offset */
  imul $56, %r9       /* r9 = (i+4)*56 */
  
  /* Get pressure values (index 4 in each cell) */
  /* p[i-2] from q[i*56 + 32] */
  movsd 32(%r13,%rbx,1), %xmm0  /* p_i_minus_2 */
  /* p[i-1] from q[(i+1)*56 + 32] */
  movsd 32(%r13,%rcx,1), %xmm1  /* p_i_minus_1 */
  /* p[i] from q[(i+2)*56 + 32] */
  movsd 32(%r13,%rax,1), %xmm2  /* p_i */
  /* p[i+1] from q[(i+3)*56 + 32] */
  movsd 32(%r13,%r8,1), %xmm3   /* p_i_plus_1 */
  /* p[i+2] from q[(i+4)*56 + 32] */
  movsd 32(%r13,%r9,1), %xmm4   /* p_i_plus_2 */
  
  /* Get gamma (index 5 in each cell) */
  movsd 40(%r13,%rax,1), %xmm5  /* gamma_i */
  
  /* Get velocities (index 1 in each cell - x-velocity) */
  movsd 8(%r13,%rax,1), %xmm6   /* v_i */
  movsd 8(%r13,%r8,1), %xmm7    /* v_i_plus_1 */
  
  /* Check if v[i+1] < v[i] */
  ucomisd %xmm6, %xmm7
  jae .no_flattening  /* If v[i+1] >= v[i], flat[i] = 1.0 */
  
  /* Compute d = |p[i+1] - p[i-1]| */
  movsd %xmm3, %xmm8
  subsd %xmm1, %xmm8
  andpd .LC_abs_mask(%rip), %xmm8  /* Take absolute value */
  
  /* Compute d_outer = |p[i+2] - p[i-2]| */
  movsd %xmm4, %xmm0
  subsd %xmm0, %xmm0
  addsd %xmm4, %xmm0
  subsd %xmm0, %xmm0
  movsd %xmm4, %xmm0
  subsd 32(%r13,%rbx,1), %xmm0
  andpd .LC_abs_mask(%rip), %xmm0  /* Take absolute value */
  
  /* b = d / max(d_outer, 1e-99) */
  movsd .LC_1e99(%rip), %xmm7
  maxsd %xmm0, %xmm7
  movsd %xmm8, %xmm0
  divsd %xmm7, %xmm0  /* b = d / denominator */
  
  /* z = d / (gamma * p[i]) */
  movsd %xmm5, %xmm4
  mulsd %xmm2, %xmm4  /* gamma * p[i] */
  movsd %xmm8, %xmm7
  divsd %xmm4, %xmm7  /* z = d / (gamma * p[i]) */
  
  /* Compute (0.85 - b) / 0.10, clamped to [0, 1] */
  movsd .LC_085(%rip), %xmm1
  subsd %xmm0, %xmm1  /* 0.85 - b */
  divsd .LC_010(%rip), %xmm1  /* (0.85 - b) / 0.10 */
  maxsd .LC_zero(%rip), %xmm1  /* max(..., 0) */
  minsd .LC_one(%rip), %xmm1   /* min(..., 1) */
  
  /* Compute (0.75 - z) / 0.50, capped at 1 */
  movsd .LC_075(%rip), %xmm4
  subsd %xmm7, %xmm4  /* 0.75 - z */
  divsd .LC_050(%rip), %xmm4  /* (0.75 - z) / 0.50 */
  minsd .LC_one(%rip), %xmm4   /* cap at 1 */
  
  /* flat[i] = max of the two values, capped at 1 */
  maxsd %xmm4, %xmm1
  minsd .LC_one(%rip), %xmm1
  
  jmp .store_result
  
.no_flattening:
  movsd .LC_one(%rip), %xmm1
  
.store_result:
  movsd %xmm1, (%r14,%r15,8)
  
  inc %r15
  jmp .loop_start
  
.loop_end:
  pop %r15
  pop %r14
  pop %r13
  pop %r12
  pop %rbx
  pop %rbp
  ret

.data
.align 8
.LC_085:     .double 0.85
.LC_010:     .double 0.10
.LC_075:     .double 0.75
.LC_050:     .double 0.50
.LC_one:     .double 1.0
.LC_zero:    .double 0.0
.LC_1e99:    .double 1e-99
.LC_abs_mask: .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff
